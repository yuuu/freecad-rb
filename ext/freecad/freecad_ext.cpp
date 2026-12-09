// Native part of freecad-rb: OpenCASCADE (OCCT) shapes for Ruby, through Rice.
//
// Defines FreeCAD::Shape (an immutable TopoDS_Shape) and FreeCAD::Kernel (the
// primitive constructors). The Ruby side (lib/freecad/*.rb) adds the friendly
// API on top; methods here take plain numbers and arrays.
#include <rice/rice.hpp>
#include <rice/stl.hpp>

#include <BRepAlgoAPI_BooleanOperation.hxx>
#include <BRepAlgoAPI_Common.hxx>
#include <BRepAlgoAPI_Cut.hxx>
#include <BRepAlgoAPI_Fuse.hxx>
#include <BRepBndLib.hxx>
#include <BRepBuilderAPI_Copy.hxx>
#include <BRepBuilderAPI_MakeFace.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_Transform.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepFilletAPI_MakeFillet.hxx>
#include <BRepGProp.hxx>
#include <BRepMesh_IncrementalMesh.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepPrimAPI_MakeCone.hxx>
#include <BRepPrimAPI_MakeCylinder.hxx>
#include <BRepPrimAPI_MakePrism.hxx>
#include <BRepPrimAPI_MakeSphere.hxx>
#include <BRepPrimAPI_MakeTorus.hxx>
#include <BRepTools.hxx>
#include <BRep_Builder.hxx>
#include <BRep_Tool.hxx>
#include <Bnd_Box.hxx>
#include <GProp_GProps.hxx>
#include <Poly_Triangulation.hxx>
#include <ShapeUpgrade_UnifySameDomain.hxx>
#include <Standard_Failure.hxx>
#include <TopExp.hxx>
#include <TopExp_Explorer.hxx>
#include <TopTools_IndexedMapOfShape.hxx>
#include <TopLoc_Location.hxx>
#include <TopTools_ListOfShape.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Compound.hxx>
#include <gp_Ax1.hxx>
#include <gp_Ax2.hxx>
#include <gp_Quaternion.hxx>
#include <gp_Trsf.hxx>

#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

using namespace Rice;

namespace {

VALUE eError = Qnil;

// Runs f, turning OCCT exceptions into FreeCAD::Error.
template <typename F>
auto guarded(F&& f) -> decltype(f())
{
  try {
    return f();
  } catch (const Standard_Failure& e) {
    const char* msg = e.GetMessageString();
    throw Rice::Exception(eError, "%s: %s", e.DynamicType()->Name(), (msg && *msg) ? msg : "(no message)");
  }
}

[[noreturn]] void fail(const std::string& msg)
{
  throw Rice::Exception(eError, "%s", msg.c_str());
}

struct Shape {
  TopoDS_Shape s;

  Shape() = default;
  explicit Shape(const TopoDS_Shape& shape) : s(shape) {}

  const TopoDS_Shape& checked() const
  {
    if (s.IsNull()) fail("null shape");
    return s;
  }
};

const char* type_name(TopAbs_ShapeEnum t)
{
  switch (t) {
    case TopAbs_COMPOUND: return "Compound";
    case TopAbs_COMPSOLID: return "CompSolid";
    case TopAbs_SOLID: return "Solid";
    case TopAbs_SHELL: return "Shell";
    case TopAbs_FACE: return "Face";
    case TopAbs_WIRE: return "Wire";
    case TopAbs_EDGE: return "Edge";
    case TopAbs_VERTEX: return "Vertex";
    default: return "Shape";
  }
}

std::vector<TopoDS_Shape> shapes_of(Array arr)
{
  std::vector<TopoDS_Shape> out;
  for (auto it = arr.begin(); it != arr.end(); ++it) {
    Data_Object<Shape> obj(*it);
    out.push_back(obj->checked());
  }
  return out;
}

Array array_of(const std::vector<TopoDS_Shape>& shapes)
{
  Array out;
  for (const auto& s : shapes) rb_ary_push(out.value(), Data_Object<Shape>(Shape(s)).value());
  return out;
}

double num(const Array& a, long i) { return NUM2DBL(rb_ary_entry(a.value(), i)); }

// ---------------------------------------------------------------- primitives
Shape make_box(double lx, double ly, double lz, double x, double y, double z)
{
  return guarded([&] { return Shape(BRepPrimAPI_MakeBox(gp_Pnt(x, y, z), lx, ly, lz).Shape()); });
}

gp_Ax2 axis(double px, double py, double pz, double dx, double dy, double dz)
{
  return gp_Ax2(gp_Pnt(px, py, pz), gp_Dir(dx, dy, dz));
}

Shape make_cylinder(double r, double h, double px, double py, double pz, double dx, double dy, double dz)
{
  return guarded([&] { return Shape(BRepPrimAPI_MakeCylinder(axis(px, py, pz, dx, dy, dz), r, h).Shape()); });
}

Shape make_cone(double r1, double r2, double h, double px, double py, double pz, double dx, double dy, double dz)
{
  return guarded([&] { return Shape(BRepPrimAPI_MakeCone(axis(px, py, pz, dx, dy, dz), r1, r2, h).Shape()); });
}

Shape make_sphere(double r, double px, double py, double pz)
{
  return guarded([&] { return Shape(BRepPrimAPI_MakeSphere(gp_Pnt(px, py, pz), r).Shape()); });
}

Shape make_torus(double r1, double r2, double px, double py, double pz, double dx, double dy, double dz)
{
  return guarded([&] { return Shape(BRepPrimAPI_MakeTorus(axis(px, py, pz, dx, dy, dz), r1, r2).Shape()); });
}

// points: flat [x0, y0, z0, x1, y1, z1, ...]
Shape make_polygon(Array points, bool closed)
{
  if (points.size() % 3 != 0 || points.size() < 6) fail("polygon needs at least two [x, y, z] points");
  return guarded([&] {
    BRepBuilderAPI_MakePolygon poly;
    for (long i = 0; i < points.size(); i += 3)
      poly.Add(gp_Pnt(num(points, i), num(points, i + 1), num(points, i + 2)));
    if (closed) poly.Close();
    if (!poly.IsDone()) fail("polygon failed");
    return Shape(poly.Wire());
  });
}

Shape make_compound(Array shapes)
{
  auto list = shapes_of(shapes);
  return guarded([&] {
    BRep_Builder b;
    TopoDS_Compound c;
    b.MakeCompound(c);
    for (const auto& s : list) b.Add(c, s);
    return Shape(c);
  });
}

Shape from_brep(std::string data)
{
  return guarded([&] {
    std::istringstream in(data);
    BRep_Builder b;
    TopoDS_Shape s;
    BRepTools::Read(s, in, b);
    if (s.IsNull()) fail("not a BREP shape");
    return Shape(s);
  });
}

// ---------------------------------------------------------------- booleans
Shape boolean(BRepAlgoAPI_BooleanOperation&& op, const Shape& self, Array others)
{
  auto tools = shapes_of(others);
  if (tools.empty()) fail("no shapes given");
  return guarded([&] {
    TopTools_ListOfShape args, ts;
    args.Append(self.checked());
    for (const auto& t : tools) ts.Append(t);
    op.SetArguments(args);
    op.SetTools(ts);
    op.SetRunParallel(Standard_True);
    op.Build();
    if (!op.IsDone() || op.HasErrors()) {
      std::ostringstream err;
      op.DumpErrors(err);
      fail("boolean operation failed: " + err.str());
    }
    return Shape(op.Shape());
  });
}

Shape fuse_all(const Shape& self, Array others) { return boolean(BRepAlgoAPI_Fuse(), self, others); }
Shape cut_all(const Shape& self, Array others) { return boolean(BRepAlgoAPI_Cut(), self, others); }
Shape common_all(const Shape& self, Array others) { return boolean(BRepAlgoAPI_Common(), self, others); }

Shape remove_splitter(const Shape& self)
{
  return guarded([&] {
    ShapeUpgrade_UnifySameDomain u(self.checked(), Standard_True, Standard_True, Standard_False);
    u.Build();
    return Shape(u.Shape());
  });
}

// ---------------------------------------------------------------- transforms
Shape moved(const Shape& self, const gp_Trsf& t)
{
  return guarded([&] { return Shape(self.checked().Moved(TopLoc_Location(t))); });
}

Shape translate(const Shape& self, double x, double y, double z)
{
  gp_Trsf t;
  t.SetTranslation(gp_Vec(x, y, z));
  return moved(self, t);
}

Shape rotate(const Shape& self, double cx, double cy, double cz, double ax, double ay, double az, double degrees)
{
  gp_Trsf t;
  t.SetRotation(gp_Ax1(gp_Pnt(cx, cy, cz), gp_Dir(ax, ay, az)), degrees * M_PI / 180.0);
  return moved(self, t);
}

Shape scale(const Shape& self, double k, double cx, double cy, double cz)
{
  return guarded([&] {
    gp_Trsf t;
    t.SetScale(gp_Pnt(cx, cy, cz), k);
    return Shape(BRepBuilderAPI_Transform(self.checked(), t, Standard_True).Shape());
  });
}

Shape copy(const Shape& self)
{
  return guarded([&] { return Shape(BRepBuilderAPI_Copy(self.checked()).Shape()); });
}

// [px, py, pz, qx, qy, qz, qw]: the shape's own location, as FreeCAD's Placement
Array placement(const Shape& self)
{
  gp_Trsf t = self.checked().Location().Transformation();
  gp_XYZ p = t.TranslationPart();
  gp_Quaternion q = t.GetRotation();
  Array out;
  for (double v : {p.X(), p.Y(), p.Z(), q.X(), q.Y(), q.Z(), q.W()}) out.push(v);
  return out;
}

// ---------------------------------------------------------------- construction from faces/wires
Shape face(const Shape& self)
{
  return guarded([&] {
    const TopoDS_Shape& s = self.checked();
    if (s.ShapeType() != TopAbs_WIRE) fail(std::string("face needs a Wire, not a ") + type_name(s.ShapeType()));
    BRepBuilderAPI_MakeFace f(TopoDS::Wire(s));
    if (!f.IsDone()) fail("face failed (is the wire planar and closed?)");
    return Shape(f.Face());
  });
}

Shape extrude(const Shape& self, double x, double y, double z)
{
  return guarded([&] { return Shape(BRepPrimAPI_MakePrism(self.checked(), gp_Vec(x, y, z)).Shape()); });
}

// Rounds edges with radius r: the given edges (from this shape), or all of them.
Shape fillet(const Shape& self, double r, Array edges)
{
  auto chosen = shapes_of(edges);
  return guarded([&] {
    const TopoDS_Shape& s = self.checked();
    BRepFilletAPI_MakeFillet f(s);
    if (chosen.empty()) {
      TopTools_IndexedMapOfShape all;
      TopExp::MapShapes(s, TopAbs_EDGE, all);
      for (int i = 1; i <= all.Extent(); i++) f.Add(r, TopoDS::Edge(all(i)));
    } else {
      for (const auto& e : chosen) {
        if (e.ShapeType() != TopAbs_EDGE) fail(std::string("fillet needs Edges, not a ") + type_name(e.ShapeType()));
        f.Add(r, TopoDS::Edge(e));
      }
    }
    f.Build();
    // OCCT can report success and still hand back a broken shape (a radius too
    // large for the faces around an edge), so check the result too
    if (!f.IsDone() || !BRepCheck_Analyzer(f.Shape()).IsValid())
      fail("fillet failed (is the radius too large for the edges?)");
    return Shape(f.Shape());
  });
}

// ---------------------------------------------------------------- queries
double volume(const Shape& self)
{
  return guarded([&] {
    GProp_GProps p;
    BRepGProp::VolumeProperties(self.checked(), p);
    return p.Mass();
  });
}

double area(const Shape& self)
{
  return guarded([&] {
    GProp_GProps p;
    BRepGProp::SurfaceProperties(self.checked(), p);
    return p.Mass();
  });
}

bool is_valid(const Shape& self)
{
  if (self.s.IsNull()) return false;
  return guarded([&] { return BRepCheck_Analyzer(self.s).IsValid() == Standard_True; });
}

bool is_null(const Shape& self) { return self.s.IsNull(); }

std::string shape_type(const Shape& self) { return type_name(self.checked().ShapeType()); }

Array sub_shapes(const Shape& self, TopAbs_ShapeEnum t)
{
  std::vector<TopoDS_Shape> out;
  for (TopExp_Explorer ex(self.checked(), t); ex.More(); ex.Next()) out.push_back(ex.Current());
  return array_of(out);
}

Array solids(const Shape& self) { return sub_shapes(self, TopAbs_SOLID); }
Array faces(const Shape& self) { return sub_shapes(self, TopAbs_FACE); }
Array edges(const Shape& self) { return sub_shapes(self, TopAbs_EDGE); }

// [xmin, ymin, zmin, xmax, ymax, zmax]
Array bound_box(const Shape& self)
{
  return guarded([&] {
    Bnd_Box box;
    BRepBndLib::AddOptimal(self.checked(), box, Standard_False, Standard_False);
    if (box.IsVoid()) fail("empty shape has no bounding box");
    double v[6];
    box.Get(v[0], v[1], v[2], v[3], v[4], v[5]);
    Array out;
    for (double x : v) out.push(x);
    return out;
  });
}

// ---------------------------------------------------------------- output
// BREP text, in the format FreeCAD stores in .FCStd (version 1, no triangulation)
std::string to_brep(const Shape& self)
{
  return guarded([&] {
    std::ostringstream out;
    BRepTools::Write(self.checked(), out, Standard_False, Standard_False, TopTools_FormatVersion_VERSION_1);
    return out.str();
  });
}

void put_u32(std::string& b, uint32_t v)
{
  for (int i = 0; i < 4; i++) b.push_back(static_cast<char>((v >> (8 * i)) & 0xff));
}

void put_f32(std::string& b, double d)
{
  float f = static_cast<float>(d);
  uint32_t v;
  std::memcpy(&v, &f, 4);
  put_u32(b, v);
}

// Binary STL. deflection: max distance (mm) between the mesh and the surface;
// angle: max angle (radians) between neighbouring facets on a curve.
std::string to_stl(const Shape& self, double deflection, double angle)
{
  return guarded([&] {
    // Mesh a copy so the result does not depend on (or leave behind) an earlier mesh
    TopoDS_Shape s = BRepBuilderAPI_Copy(self.checked()).Shape();
    BRepMesh_IncrementalMesh mesh(s, deflection, Standard_False, angle, Standard_True);
    if (!mesh.IsDone()) fail("meshing failed");

    std::string tris;
    uint32_t count = 0;
    for (TopExp_Explorer ex(s, TopAbs_FACE); ex.More(); ex.Next()) {
      const TopoDS_Face& f = TopoDS::Face(ex.Current());
      TopLoc_Location loc;
      Handle(Poly_Triangulation) t = BRep_Tool::Triangulation(f, loc);
      if (t.IsNull()) continue;
      const gp_Trsf tr = loc.Transformation();
      const bool reversed = f.Orientation() == TopAbs_REVERSED;
      for (int i = 1; i <= t->NbTriangles(); i++) {
        int n1, n2, n3;
        t->Triangle(i).Get(n1, n2, n3);
        if (reversed) std::swap(n2, n3);
        gp_Pnt p1 = t->Node(n1).Transformed(tr);
        gp_Pnt p2 = t->Node(n2).Transformed(tr);
        gp_Pnt p3 = t->Node(n3).Transformed(tr);
        gp_Vec n = gp_Vec(p1, p2).Crossed(gp_Vec(p1, p3));
        double len = n.Magnitude();
        if (len > 0) n /= len;
        for (double v : {n.X(), n.Y(), n.Z(), p1.X(), p1.Y(), p1.Z(), p2.X(), p2.Y(), p2.Z(), p3.X(), p3.Y(), p3.Z()})
          put_f32(tris, v);
        tris.append(2, '\0');
        count++;
      }
    }
    std::string out(80, '\0');
    const char header[] = "binary STL written by freecad-rb (OpenCASCADE)";
    std::memcpy(out.data(), header, sizeof(header) - 1);
    put_u32(out, count);
    out += tris;
    return out;
  });
}

}  // namespace

extern "C" void Init_freecad_ext()
{
  Module mFreeCAD = define_module("FreeCAD");
  eError = rb_define_class_under(mFreeCAD.value(), "Error", rb_eStandardError);

  define_class_under<Shape>(mFreeCAD, "Shape")
      .define_method("fuse_all", &fuse_all)
      .define_method("cut_all", &cut_all)
      .define_method("common_all", &common_all)
      .define_method("remove_splitter", &remove_splitter)
      .define_method("translate_xyz", &translate)
      .define_method("rotate_xyz", &rotate)
      .define_method("scale_xyz", &scale)
      .define_method("copy", &copy)
      .define_method("placement_values", &placement)
      .define_method("face", &face)
      .define_method("extrude_xyz", &extrude)
      .define_method("fillet_edges", &fillet)
      .define_method("volume", &volume)
      .define_method("area", &area)
      .define_method("valid?", &is_valid)
      .define_method("null?", &is_null)
      .define_method("shape_type", &shape_type)
      .define_method("solids", &solids)
      .define_method("faces", &faces)
      .define_method("edges", &edges)
      .define_method("bound_box_values", &bound_box)
      .define_method("to_brep", &to_brep)
      .define_method("to_stl", &to_stl)
      .define_singleton_function("from_brep", &from_brep);

  define_module_under(mFreeCAD, "Kernel")
      .define_module_function("box", &make_box)
      .define_module_function("cylinder", &make_cylinder)
      .define_module_function("cone", &make_cone)
      .define_module_function("sphere", &make_sphere)
      .define_module_function("torus", &make_torus)
      .define_module_function("polygon", &make_polygon)
      .define_module_function("compound", &make_compound);
}
