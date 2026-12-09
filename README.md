# freecad-rb

Solid modeling in Ruby on [OpenCASCADE](https://dev.opencascade.org/) (OCCT),
the geometry kernel FreeCAD is built on, with documents saved as FreeCAD
`.FCStd` files. FreeCAD itself is not needed to build models; open the result
in FreeCAD to look at it.

```ruby
require "freecad"
include FreeCAD::DSL

plate = centered_box(60, 40, 3) - cylinder(5, 5, at: [0, 0, -1])
plate = plate.remove_splitter
puts plate.volume, plate.valid?

doc = FreeCAD::Document.new("Plate")
doc.add_shape("Plate", plate)
doc.save("plate.FCStd")
plate.on_floor.export_stl("plate.stl", tolerance: 0.05)
```

## How it works

- `ext/freecad/freecad_ext.cpp` wraps the OCCT calls (primitives, booleans,
  transforms, measurements, meshing, BREP) as a Ruby C++ extension written
  with [Rice](https://github.com/ruby-rice/rice).
- `FreeCAD::Document` writes an `.FCStd` file itself: a zip of `Document.xml`
  and one BREP file per shape, the same layout FreeCAD saves. It holds
  `Part::Feature` objects (shape, label, placement, visibility) and groups.
  FreeCAD rebuilds anything else (element maps, view data) when it opens the file.
- STL files are written from OCCT's mesh directly (binary STL).

## Requirements

- Ruby 3.2 or later and a C++17 compiler
- OpenCASCADE 7.6 or later, with headers

```sh
# Debian / Ubuntu
sudo apt install libocct-foundation-dev libocct-modeling-data-dev libocct-modeling-algorithms-dev
# OCCT somewhere else
gem install freecad-rb -- --with-occt-include=/path/include/opencascade --with-occt-lib=/path/lib
```

## API

### Primitives (`FreeCAD::Part`, also in `FreeCAD::DSL`)

Points and directions are `FreeCAD::Vector`s or `[x, y, z]` arrays.

| Ruby | FreeCAD (Python) |
|---|---|
| `box(lx, ly, lz, at:)` | `Part.makeBox` (min corner at `at`) |
| `centered_box(lx, ly, lz, cx:, cy:, z0:)` | box centered in XY, from `z0` up |
| `cylinder(r, h, at:, dir:)` | `Part.makeCylinder` |
| `cone(r1, r2, h, at:, dir:)` | `Part.makeCone` |
| `sphere(r, at:)` | `Part.makeSphere` |
| `torus(r1, r2, at:, dir:)` | `Part.makeTorus` |
| `polygon(points, closed: true)` | `Part.makePolygon` |
| `face(wire)` | `Part.Face` |
| `prism(points, height, dir:)` | polygon face extruded |
| `compound(shapes)` | `Part.makeCompound` |
| `vec(x, y, z)` | `FreeCAD.Vector` |

### Shapes (`FreeCAD::Shape`)

Shapes are immutable: every operation returns a new shape. Where Python's
`shape.translate(v)` moved the shape in place, write `shape = shape.translate(v)`.

```ruby
a + b        a.fuse(b, c)     # fuse; several shapes or an array
a - b        a.cut([b, c])
a & b        a.common(b)
s.remove_splitter  s.copy
s.translate(v)  s.rotate(center, axis, degrees)  s.scale(k, center)  s.extrude(v)
s.fillet(r)  s.fillet(r, s.edges.first(4))   # all edges, or the given ones
s.volume  s.area  s.valid?  s.null?  s.shape_type  s.solids  s.faces  s.edges
s.bound_box        # FreeCAD::BoundBox: x_min .. z_max, x_length, center (XMin, XLength also work)
s.on_floor         # moved so its bottom is at Z=0
s.export_stl(path, tolerance: 0.05, angle: 0.5)
s.export_brep(path)   FreeCAD::Shape.read_brep(path)
```

OCCT failures are raised as `FreeCAD::Error`.

### Documents (`FreeCAD::Document`)

```ruby
doc = FreeCAD::Document.new("RoverFrame")
printed = doc.add_group("Printed")
doc.add_shape("Base_Plate", base, group: printed)
doc.add_shape("Ref_Ball_-45", ball, visible: false)   # name becomes Ref_Ball__45, label stays
doc.save("frame.FCStd")
```

Names follow FreeCAD's rules (letters, digits and `_`; a clash gets `001`
appended); the label keeps the name as given.

## Development

```sh
bundle install
bundle exec rake          # compiles the extension, then runs the tests
ruby -Ilib examples/dice.rb    # writes dice.FCStd and dice.stl
```

## Releasing

Releases go to RubyGems.org through trusted publishing
(`.github/workflows/release.yml`; no API key is stored).

1. Bump `FreeCAD::VERSION` in `lib/freecad/version.rb` and push it to `main`.
2. Run the **Release** workflow from the Actions tab. It compiles and tests,
   tags `v<version>`, pushes the tag and publishes the gem.

One-time setup on RubyGems.org (before the first release): add a pending
trusted publisher for gem `freecad-rb`, repository `yuuu/freecad-rb`, workflow
`release.yml`, environment `rubygems`.

## License

MIT
