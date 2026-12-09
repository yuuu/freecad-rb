# frozen_string_literal: true

module FreeCAD
  # A 3D vector, held in Ruby and sent to FreeCAD as a FreeCAD.Vector.
  class Vector
    attr_reader :x, :y, :z

    def self.[](x = 0, y = 0, z = 0) = new(x, y, z)

    # Accepts a Vector or an [x, y, z] array.
    def self.coerce(v)
      case v
      when Vector then v
      when Array then new(*v)
      else raise TypeError, "cannot make a Vector from #{v.inspect}"
      end
    end

    def initialize(x = 0, y = 0, z = 0)
      @x = Float(x)
      @y = Float(y)
      @z = Float(z)
      freeze
    end

    def +(other) = (o = Vector.coerce(other); Vector.new(x + o.x, y + o.y, z + o.z))
    def -(other) = (o = Vector.coerce(other); Vector.new(x - o.x, y - o.y, z - o.z))
    def *(k) = Vector.new(x * k, y * k, z * k)
    def /(k) = Vector.new(x / k, y / k, z / k)
    def -@ = Vector.new(-x, -y, -z)
    def dot(other) = (o = Vector.coerce(other); x * o.x + y * o.y + z * o.z)

    def cross(other)
      o = Vector.coerce(other)
      Vector.new(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    end

    def length = Math.sqrt(dot(self))
    def to_a = [x, y, z]
    def ==(other) = other.is_a?(Vector) && to_a == other.to_a
    alias eql? ==
    def hash = to_a.hash
    def inspect = "Vector(#{x}, #{y}, #{z})"
    alias to_s inspect

    ZERO = new(0, 0, 0)
    X = new(1, 0, 0)
    Y = new(0, 1, 0)
    Z = new(0, 0, 1)
  end

  # FreeCAD.BoundBox as a Ruby value. FreeCAD's own names (XMin, XLength, ...)
  # work too, so code ported from Python reads the same.
  BoundBox = Struct.new(:x_min, :y_min, :z_min, :x_max, :y_max, :z_max) do
    def x_length = x_max - x_min
    def y_length = y_max - y_min
    def z_length = z_max - z_min
    def min = Vector.new(x_min, y_min, z_min)
    def max = Vector.new(x_max, y_max, z_max)
    def center = (min + max) / 2.0

    %w[x y z].each do |a|
      define_method("#{a.upcase}Min") { public_send("#{a}_min") }
      define_method("#{a.upcase}Max") { public_send("#{a}_max") }
      define_method("#{a.upcase}Length") { public_send("#{a}_length") }
    end
    alias_method :Center, :center
  end
end
