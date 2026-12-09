# frozen_string_literal: true

# A six-sided die: a cube with filleted edges and hemispherical pips.
# Opposite faces add up to seven.
#
#   bundle exec rake compile
#   ruby -Ilib examples/dice.rb   # writes dice.FCStd and dice.stl here
require "freecad"
include FreeCAD::DSL

SIZE = 16.0          # edge length
EDGE_R = 1.5         # fillet radius of the edges and corners
PIP_R = 1.4          # pip radius (and depth)
PIP_PITCH = SIZE / 4 # distance from a face's center to an outer pip

# Pip positions on a face, in units of PIP_PITCH along the face's two axes
PIPS = {
  1 => [[0, 0]],
  2 => [[-1, -1], [1, 1]],
  3 => [[-1, -1], [0, 0], [1, 1]],
  4 => [[-1, -1], [-1, 1], [1, -1], [1, 1]],
  5 => [[-1, -1], [-1, 1], [0, 0], [1, -1], [1, 1]],
  6 => [[-1, -1], [-1, 0], [-1, 1], [1, -1], [1, 0], [1, 1]]
}.freeze

# Each face: number => [outward normal, and the two axes across the face]
FACES = {
  1 => [vec(0, 0, 1), vec(1, 0, 0), vec(0, 1, 0)],
  6 => [vec(0, 0, -1), vec(1, 0, 0), vec(0, -1, 0)],
  2 => [vec(1, 0, 0), vec(0, 1, 0), vec(0, 0, 1)],
  5 => [vec(-1, 0, 0), vec(0, -1, 0), vec(0, 0, 1)],
  3 => [vec(0, 1, 0), vec(-1, 0, 0), vec(0, 0, 1)],
  4 => [vec(0, -1, 0), vec(1, 0, 0), vec(0, 0, 1)]
}.freeze

def pips
  FACES.flat_map do |n, (normal, u, v)|
    PIPS.fetch(n).map do |a, b|
      center = normal * (SIZE / 2) + u * (a * PIP_PITCH) + v * (b * PIP_PITCH)
      sphere(PIP_R, at: center)
    end
  end
end

# Centered on the origin
body = centered_box(SIZE, SIZE, SIZE, z0: -SIZE / 2).fillet(EDGE_R)
dice = body.cut(pips)

bb = dice.bound_box
printf("Dice valid=%s solids=%d faces=%d vol=%.0fmm3 size %.1f x %.1f x %.1f mm\n",
       dice.valid?, dice.solids.size, dice.faces.size, dice.volume, bb.x_length, bb.y_length, bb.z_length)

doc = FreeCAD::Document.new("Dice")
doc.add_shape("Dice", dice, group: doc.add_group("Printed"))
doc.save("dice.FCStd")
dice.on_floor.export_stl("dice.stl", tolerance: 0.02)
