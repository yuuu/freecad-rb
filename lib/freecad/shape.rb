# frozen_string_literal: true

module FreeCAD
  # An OpenCASCADE shape (Solid, Compound, Face, Wire, ...). Shapes are
  # immutable: every operation returns a new shape.
  #
  #   a + b   a.fuse(b, c)    fuse, with one shape or several
  #   a - b   a.cut(b, c)     cut
  #   a & b   a.common(b)     common (a intersected with the union of the others)
  #
  # The native methods are in ext/freecad/freecad_ext.cpp.
  class Shape
    def fuse(*others) = fuse_all(others.flatten)
    def cut(*others) = cut_all(others.flatten)
    def common(*others) = common_all(others.flatten)
    alias + fuse
    alias - cut
    alias & common

    def translate(v)
      v = Vector.coerce(v)
      translate_xyz(v.x, v.y, v.z)
    end

    # Rotated by degrees about the axis through center.
    def rotate(center, axis, degrees)
      c = Vector.coerce(center)
      a = Vector.coerce(axis)
      rotate_xyz(c.x, c.y, c.z, a.x, a.y, a.z, degrees)
    end

    def scale(factor, center = Vector::ZERO)
      c = Vector.coerce(center)
      scale_xyz(factor, c.x, c.y, c.z)
    end

    # Extruded along v (a face makes a solid, a wire a shell).
    def extrude(v)
      v = Vector.coerce(v)
      extrude_xyz(v.x, v.y, v.z)
    end

    # Edges rounded with radius r: the given edges (from shape.edges), or all.
    def fillet(radius, edges = []) = fillet_edges(radius, Array(edges))

    def bound_box = BoundBox.new(*bound_box_values)

    # The shape's own location: [position Vector, quaternion [x, y, z, w]].
    def placement
      v = placement_values
      [Vector.new(*v[0, 3]), v[3, 4]]
    end

    # The shape moved so that its bounding box sits on Z=0 (a print orientation).
    def on_floor = translate([0, 0, -bound_box.z_min])

    # Writes a binary STL. tolerance: maximum distance (mm) between the mesh and
    # the surface; angle: maximum angle (radians) between facets along a curve.
    def export_stl(path, tolerance: 0.05, angle: 0.5)
      write(path, to_stl(tolerance, angle))
    end

    # Writes the shape as an OpenCASCADE BREP file (FreeCAD opens .brep).
    def export_brep(path) = write(path, to_brep)

    def self.read_brep(path) = from_brep(File.binread(path))

    def inspect
      return "#<FreeCAD::Shape null>" if null?

      bb = bound_box
      format("#<FreeCAD::Shape %s X[%.2f,%.2f] Y[%.2f,%.2f] Z[%.2f,%.2f]>",
             shape_type, bb.x_min, bb.x_max, bb.y_min, bb.y_max, bb.z_min, bb.z_max)
    rescue Error
      "#<FreeCAD::Shape #{shape_type}>"
    end

    private

    def write(path, data)
      path = File.expand_path(path)
      FileUtils.mkdir_p(File.dirname(path))
      File.binwrite(path, data)
      path
    end
  end
end
