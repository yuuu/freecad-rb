# frozen_string_literal: true

require_relative "test_helper"

class VectorTest < Minitest::Test
  V = FreeCAD::Vector

  def test_arithmetic
    assert_equal V[5, 7, 9], V[1, 2, 3] + V[4, 5, 6]
    assert_equal V[1, 1, 1], V[2, 3, 4] - [1, 2, 3]
    assert_equal V[2, 4, 6], V[1, 2, 3] * 2
    assert_equal V[0, 0, 1], V::X.cross(V::Y)
    assert_in_delta 5.0, V[3, 4, 0].length
  end

  def test_coerce
    assert_equal V[1, 2, 3], V.coerce([1, 2, 3])
    assert_raises(TypeError) { V.coerce("x") }
  end

  def test_bound_box_names
    bb = FreeCAD::BoundBox.new(-1, -2, 0, 1, 2, 3)
    assert_equal 2, bb.x_length
    assert_equal bb.z_max, bb.ZMax
    assert_equal 4, bb.YLength
    assert_equal V[0, 0, 1.5], bb.center
  end
end
