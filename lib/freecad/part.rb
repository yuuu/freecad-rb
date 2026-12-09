# frozen_string_literal: true

module FreeCAD
  # Primitive shapes. Points and directions are Vectors or [x, y, z] arrays.
  #
  #   include FreeCAD::Part
  #   plate = box(60, 40, 3) - cylinder(5, 10, at: [30, 20, -1])
  module Part
    module_function

    # A box with its minimum corner at `at`.
    def box(lx, ly, lz, at: Vector::ZERO)
      p = Vector.coerce(at)
      Kernel.box(lx, ly, lz, p.x, p.y, p.z)
    end

    # A box centered on (cx, cy) in XY, from z0 upward.
    def centered_box(lx, ly, lz, cx: 0, cy: 0, z0: 0)
      box(lx, ly, lz, at: [cx - lx / 2.0, cy - ly / 2.0, z0])
    end

    # A cylinder whose base circle is centered on `at`, extending along `dir`.
    def cylinder(radius, height, at: Vector::ZERO, dir: Vector::Z)
      Kernel.cylinder(radius, height, *Vector.coerce(at).to_a, *Vector.coerce(dir).to_a)
    end

    # A cone (or frustum) from radius r1 at `at` to r2 at `at + height * dir`.
    def cone(r1, r2, height, at: Vector::ZERO, dir: Vector::Z)
      Kernel.cone(r1, r2, height, *Vector.coerce(at).to_a, *Vector.coerce(dir).to_a)
    end

    def sphere(radius, at: Vector::ZERO)
      Kernel.sphere(radius, *Vector.coerce(at).to_a)
    end

    # A torus: r1 from the axis to the tube center, r2 the tube radius.
    def torus(r1, r2, at: Vector::ZERO, dir: Vector::Z)
      Kernel.torus(r1, r2, *Vector.coerce(at).to_a, *Vector.coerce(dir).to_a)
    end

    # A wire through points; closed: true joins the last point to the first.
    def polygon(points, closed: true)
      pts = points.map { Vector.coerce(_1) }
      pts.pop if closed && pts.size > 2 && pts.first == pts.last
      Kernel.polygon(pts.flat_map(&:to_a), closed)
    end

    # A planar face bounded by a closed wire.
    def face(wire) = wire.face

    # A polygon extruded along `dir` by `height`.
    def prism(points, height, dir: Vector::Z)
      polygon(points).face.extrude(Vector.coerce(dir) * height)
    end

    # Several shapes held together, without a boolean.
    def compound(shapes) = Kernel.compound(shapes.flatten)
  end
end
