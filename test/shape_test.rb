# frozen_string_literal: true

require_relative "test_helper"
require "tmpdir"

class ShapeTest < Minitest::Test
  include FreeCAD::DSL

  def test_primitives
    assert_in_delta 6000.0, box(10, 20, 30).volume, 1e-9
    assert_in_delta Math::PI * 4 * 5, cylinder(2, 5).volume, 1e-9
    assert_in_delta Math::PI / 3 * 3 * (4 + 2 + 1), cone(2, 1, 3).volume, 1e-9
    assert_in_delta 4.0 / 3 * Math::PI * 27, sphere(3).volume, 1e-6
    assert_in_delta 2 * Math::PI**2 * 10 * 4, torus(10, 2).volume, 1e-6
    assert_equal "Solid", box(1, 1, 1).shape_type
    assert box(1, 1, 1).valid?
  end

  def test_placement_keywords
    bb = box(1, 2, 3, at: [10, 0, -1]).bound_box
    assert_equal [10, 0, -1, 11, 2, 2], bb.to_a.map { _1.round(9) }
    bb = centered_box(4, 6, 1, cx: 1, cy: 2, z0: 5).bound_box
    assert_equal [-1, -1, 5, 3, 5, 6], bb.to_a.map { _1.round(9) }
    bb = cylinder(1, 10, at: [0, 5, 0], dir: [0, -1, 0]).bound_box
    assert_in_delta(-5.0, bb.y_min, 1e-9)
    assert_in_delta 5.0, bb.y_max, 1e-9
  end

  def test_booleans
    plate = centered_box(40, 30, 5) - cylinder(5, 7, at: [0, 0, -1])
    assert_in_delta 40 * 30 * 5 - Math::PI * 25 * 5, plate.volume, 1e-6
    a = box(10, 10, 10)
    b = box(10, 10, 10, at: [5, 0, 0])
    c = box(10, 10, 10, at: [0, 0, 20])
    assert_in_delta 1500.0, (a + b).volume, 1e-6
    assert_in_delta 2500.0, a.fuse(b, c).volume, 1e-6
    assert_in_delta 2500.0, a.fuse([b, c]).volume, 1e-6
    assert_in_delta 500.0, (a & b).volume, 1e-6
    assert_in_delta 0.0, a.common(c).volume, 1e-9
    assert_in_delta 500.0, a.cut(b, c).volume, 1e-6
  end

  def test_remove_splitter
    two = box(10, 10, 10) + box(10, 10, 10, at: [10, 0, 0])
    assert_operator two.faces.size, :>, 6
    one = two.remove_splitter
    assert_equal 6, one.faces.size
    assert_equal 1, one.solids.size
    assert_in_delta 2000.0, one.volume, 1e-6
  end

  def test_transforms_return_new_shapes
    a = box(10, 2, 2)
    moved = a.translate([5, 0, 0])
    assert_in_delta 0.0, a.bound_box.x_min, 1e-9
    assert_in_delta 5.0, moved.bound_box.x_min, 1e-9
    turned = a.rotate([0, 0, 0], [0, 0, 1], 90)
    assert_in_delta 10.0, turned.bound_box.y_length, 1e-6
    assert_in_delta 2.0, turned.bound_box.x_length, 1e-6
    assert_in_delta 8000.0, box(10, 10, 10).scale(2).volume, 1e-6
    assert_in_delta 3.0, box(1, 1, 1).translate([0, 0, 3]).placement[0].z, 1e-9
    assert_in_delta 0.0, a.translate([0, 0, 7]).on_floor.bound_box.z_min, 1e-9
  end

  def test_prism_and_polygon
    tri = prism([[0, 0, 0], [10, 0, 0], [0, 10, 0]], 2)
    assert_in_delta 100.0, tri.volume, 1e-9
    assert_equal "Wire", polygon([[0, 0, 0], [1, 0, 0], [1, 1, 0]]).shape_type
    assert_equal "Face", face(polygon([[0, 0, 0], [1, 0, 0], [1, 1, 0]])).shape_type
    assert_equal "Compound", compound([box(1, 1, 1), sphere(1, at: [5, 0, 0])]).shape_type
  end

  def test_fillet
    a = 10.0
    r = 1.0
    rounded = box(a, a, a).fillet(r)
    expected = a**3 - 12 * (1 - Math::PI / 4) * r**2 * (a - 2 * r) - 8 * (1 - Math::PI / 6) * r**3
    assert_in_delta expected, rounded.volume, 1e-6
    assert rounded.valid?
    cube = box(a, a, a)
    one_edge = cube.fillet(r, cube.edges.first)
    assert_in_delta a**3 - (1 - Math::PI / 4) * r**2 * a, one_edge.volume, 1e-6
    assert_raises(FreeCAD::Error) { box(a, a, a).fillet(6) }
  end

  def test_errors
    assert_raises(FreeCAD::Error) { box(0, 1, 1) }
    assert_raises(FreeCAD::Error) { box(1, 1, 1).face }
    assert_raises(FreeCAD::Error) { box(1, 1, 1).fuse }
  end

  def test_brep_round_trip
    s = (box(10, 10, 10) - sphere(4, at: [5, 5, 10])).rotate([0, 0, 0], [1, 0, 0], 30)
    t = FreeCAD::Shape.from_brep(s.to_brep)
    assert_match(/\ACASCADE Topology V1/, s.to_brep.lstrip)
    assert_in_delta s.volume, t.volume, 1e-6
    assert_equal s.bound_box.to_a.map { _1.round(6) }, t.bound_box.to_a.map { _1.round(6) }
  end

  def test_stl
    Dir.mktmpdir do |dir|
      path = cylinder(5, 10).export_stl(File.join(dir, "sub", "c.stl"), tolerance: 0.01)
      data = File.binread(path)
      count = data[80, 4].unpack1("V")
      assert_operator count, :>, 100
      assert_equal 84 + 50 * count, data.bytesize
      zs = (0...count).flat_map { |i| data[84 + 50 * i + 12, 36].unpack("e9").values_at(2, 5, 8) }
      assert_in_delta 0.0, zs.min, 1e-4
      assert_in_delta 10.0, zs.max, 1e-4
    end
  end
end
