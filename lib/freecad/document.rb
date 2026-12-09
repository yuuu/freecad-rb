# frozen_string_literal: true

require_relative "zip_writer"

module FreeCAD
  # A FreeCAD document, written as an .FCStd file that FreeCAD opens.
  #
  #   doc = FreeCAD::Document.new("RoverFrame")
  #   printed = doc.add_group("Printed")
  #   doc.add_shape("Base_Plate", base, group: printed)
  #   doc.save("frame.FCStd")
  #
  # An .FCStd file is a zip of Document.xml and one BREP file per shape. Only
  # what a script needs is written: Part::Feature objects (shape, label,
  # placement, visibility) and groups. FreeCAD fills in the rest on load.
  class Document
    # Object in the document. name is FreeCAD's internal name (an identifier,
    # unique in the document); label is what the tree shows.
    Feature = Struct.new(:name, :label, :shape, :visible)
    Group = Struct.new(:name, :label, :members) do
      def add(*objects)
        members.concat(objects.flatten)
        self
      end
    end

    PROGRAM_VERSION = "1.0R0 (freecad-rb #{VERSION})".freeze
    # The element map version FreeCAD 1.x stamps on a shape. A shape saved
    # without one counts as an old (pre-1.0) shape, and FreeCAD then asks for a
    # recompute to migrate the document. The shapes are written with an empty
    # element map, as FreeCAD itself saves a shape that has none.
    ELEMENT_MAP_VERSION = "15.70200.5"

    attr_reader :name, :objects

    def initialize(name = "Unnamed")
      @name = name
      @objects = []
    end

    def add_shape(name, shape, label: name, group: nil, visible: true)
      raise TypeError, "#{name}: not a FreeCAD::Shape" unless shape.is_a?(Shape)
      raise Error, "#{name}: null shape" if shape.null?

      add(Feature.new(unique_name(name), label.to_s, shape, visible), group)
    end

    def add_group(name, label: name, group: nil)
      add(Group.new(unique_name(name), label.to_s, []), group)
    end

    def [](name) = @objects.find { _1.name == name || _1.label == name }

    # Writes the .FCStd file and returns its path.
    def save(path)
      path = File.expand_path(path)
      FileUtils.mkdir_p(File.dirname(path))
      zip = ZipWriter.new
      zip.add("Document.xml", document_xml)
      @objects.grep(Feature).each { zip.add(brep_file(_1), _1.shape.to_brep) }
      File.binwrite(path, zip.to_s(comment: "FreeCAD Document"))
      path
    end

    # Document.xml, as FreeCAD lays it out.
    def document_xml
      x = XML.new
      x.line(%(<?xml version='1.0' encoding='utf-8'?>))
      x.line("<!--")
      x.line(" FreeCAD Document, see https://www.freecad.org for more information...")
      x.line("-->")
      x.block(%(<Document SchemaVersion="4" ProgramVersion="#{x.esc(PROGRAM_VERSION)}" FileVersion="1">), "</Document>") do
        x.block(%(<Properties Count="1" TransientCount="0">), "</Properties>") do
          string_property(x, "Label", @name)
        end
        write_objects(x)
        write_object_data(x)
      end
      x.to_s
    end

    private

    def add(obj, group)
      @objects << obj
      group&.add(obj)
      obj
    end

    # FreeCAD's rule: letters, digits and _, not starting with a digit; a
    # clash gets a number appended (Box, Box001, ...).
    def unique_name(name)
      base = name.to_s.gsub(/[^A-Za-z0-9_]/, "_")
      base = "_#{base}" if base.empty? || base.match?(/\A\d/)
      taken = @objects.map(&:name)
      return base unless taken.include?(base)

      (1..).lazy.map { format("%s%03d", base, _1) }.find { !taken.include?(_1) }
    end

    def brep_file(feature) = "#{feature.name}.Shape.brp"

    def type_of(obj) = obj.is_a?(Group) ? "App::DocumentObjectGroup" : "Part::Feature"

    def write_objects(x)
      x.block(%(<Objects Count="#{@objects.size}" Dependencies="1">), "</Objects>") do
        @objects.each do |o|
          deps = o.is_a?(Group) ? o.members : []
          if deps.empty?
            x.line(%(<ObjectDeps Name="#{o.name}" Count="0"/>))
          else
            x.block(%(<ObjectDeps Name="#{o.name}" Count="#{deps.size}">), "</ObjectDeps>") do
              deps.each { x.line(%(<Dep Name="#{_1.name}"/>)) }
            end
          end
        end
        @objects.each.with_index(1) do |o, id|
          x.line(%(<Object type="#{type_of(o)}" name="#{o.name}" id="#{id}" />))
        end
      end
    end

    def write_object_data(x)
      x.block(%(<ObjectData Count="#{@objects.size}">), "</ObjectData>") do
        @objects.each { _1.is_a?(Group) ? write_group(x, _1) : write_feature(x, _1) }
      end
    end

    def write_group(x, g)
      x.block(%(<Object name="#{g.name}" Extensions="True">), "</Object>") do
        x.block(%(<Extensions Count="1">), "</Extensions>") do
          x.line(%(<Extension type="App::GroupExtension" name="GroupExtension">))
          x.line("</Extension>")
        end
        x.block(%(<Properties Count="3" TransientCount="0">), "</Properties>") do
          x.block(%(<Property name="Group" type="App::PropertyLinkList">), "</Property>") do
            x.block(%(<LinkList count="#{g.members.size}">), "</LinkList>") do
              g.members.each { x.line(%(<Link value="#{_1.name}"/>)) }
            end
          end
          string_property(x, "Label", g.label)
          bool_property(x, "Visibility", true)
        end
      end
    end

    def write_feature(x, f)
      pos, (q0, q1, q2, q3) = f.shape.placement
      angle, axis = axis_angle(q0, q1, q2, q3)
      x.block(%(<Object name="#{f.name}">), "</Object>") do
        x.block(%(<Properties Count="4" TransientCount="0">), "</Properties>") do
          string_property(x, "Label", f.label)
          x.block(%(<Property name="Placement" type="App::PropertyPlacement">), "</Property>") do
            attrs = { Px: pos.x, Py: pos.y, Pz: pos.z, Q0: q0, Q1: q1, Q2: q2, Q3: q3,
                      A: angle, Ox: axis[0], Oy: axis[1], Oz: axis[2] }
            x.line("<PropertyPlacement #{attrs.map { |k, v| %(#{k}="#{num(v)}") }.join(" ")}/>")
          end
          x.block(%(<Property name="Shape" type="Part::PropertyPartShape">), "</Property>") do
            x.line(%(<Part ElementMap="#{ELEMENT_MAP_VERSION}" file="#{brep_file(f)}"/>))
            x.line("<ElementMap/>")
          end
          bool_property(x, "Visibility", f.visible)
        end
      end
    end

    # The quaternion (x, y, z, w) as an angle (radians) about a unit axis.
    def axis_angle(qx, qy, qz, qw)
      s = Math.sqrt(qx * qx + qy * qy + qz * qz)
      return [0.0, [0.0, 0.0, 1.0]] if s < 1e-12

      [2 * Math.atan2(s, qw), [qx / s, qy / s, qz / s]]
    end

    def num(v) = format("%.16f", v.abs < 1e-15 ? 0.0 : v)

    def string_property(x, name, value)
      x.block(%(<Property name="#{name}" type="App::PropertyString">), "</Property>") do
        x.line(%(<String value="#{x.esc(value)}"/>))
      end
    end

    def bool_property(x, name, value)
      x.block(%(<Property name="#{name}" type="App::PropertyBool">), "</Property>") do
        x.line(%(<Bool value="#{value ? "true" : "false"}"/>))
      end
    end

    # Indented XML lines, 4 spaces a level like FreeCAD's own.
    class XML
      ESCAPES = { "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", '"' => "&quot;", "'" => "&apos;" }.freeze

      def initialize
        @out = +""
        @depth = 0
      end

      def line(s) = @out << ("    " * @depth) << s << "\n"

      def block(open, close)
        line(open)
        @depth += 1
        yield
        @depth -= 1
        line(close)
      end

      def esc(s) = s.to_s.gsub(/[&<>"']/, ESCAPES)
      def to_s = @out
    end
  end
end
