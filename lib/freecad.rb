# frozen_string_literal: true

require "fileutils"
require_relative "freecad/version"
require_relative "freecad/errors"
require_relative "freecad/vector"
require_relative "freecad/freecad_ext"
require_relative "freecad/shape"
require_relative "freecad/part"
require_relative "freecad/document"

# Solid modeling in Ruby on OpenCASCADE, the geometry kernel FreeCAD uses, with
# documents saved as FreeCAD .FCStd files. FreeCAD itself is not needed.
#
#   require "freecad"
#   include FreeCAD::DSL
#
#   plate = centered_box(60, 40, 3) - cylinder(5, 5, at: [0, 0, -1])
#   plate.export_stl("plate.stl")
module FreeCAD
  # Everything a model script needs: the Part primitives and vec.
  module DSL
    include Part

    def vec(x = 0, y = 0, z = 0) = Vector.new(x, y, z)

    private :vec
  end
end
