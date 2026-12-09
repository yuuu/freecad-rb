# frozen_string_literal: true

require_relative "test_helper"
require "tmpdir"
require "rexml/document"
require "zip"

class DocumentTest < Minitest::Test
  include FreeCAD::DSL

  def build
    doc = FreeCAD::Document.new("Rover & Co")
    printed = doc.add_group("Printed")
    doc.add_shape("Plate", box(10, 10, 2), group: printed)
    doc.add_shape("Wheel", cylinder(5, 2).rotate([0, 0, 0], [1, 0, 0], -90).translate([0, 39, 30]),
                  group: printed)
    doc.add_shape("Ball_-45", sphere(3), visible: false)
    doc.add_shape("Plate", box(1, 1, 1))
    doc
  end

  def test_names_follow_freecad_rules
    doc = build
    assert_equal %w[Printed Plate Wheel Ball__45 Plate001], doc.objects.map(&:name)
    assert_equal "Ball_-45", doc["Ball__45"].label
  end

  def test_document_xml
    xml = REXML::Document.new(build.document_xml)
    root = xml.root
    assert_equal "4", root.attributes["SchemaVersion"]
    assert_equal "Rover & Co", REXML::XPath.first(root, "Properties/Property[@name='Label']/String").attributes["value"]
    objs = REXML::XPath.match(root, "Objects/Object").map { [_1.attributes["type"], _1.attributes["name"]] }
    assert_equal ["App::DocumentObjectGroup", "Printed"], objs.first
    assert_equal 5, objs.size
    links = REXML::XPath.match(root, "ObjectData/Object[@name='Printed']//Link").map { _1.attributes["value"] }
    assert_equal %w[Plate Wheel], links
    part = REXML::XPath.first(root, "ObjectData/Object[@name='Wheel']//Part")
    assert_equal "Wheel.Shape.brp", part.attributes["file"]
    assert_equal FreeCAD::Document::ELEMENT_MAP_VERSION, part.attributes["ElementMap"]
    assert_equal "ElementMap", part.next_element.name
    pl = REXML::XPath.first(root, "ObjectData/Object[@name='Wheel']//PropertyPlacement").attributes
    assert_in_delta 39.0, pl["Py"].to_f, 1e-9
    assert_in_delta 30.0, pl["Pz"].to_f, 1e-9
    assert_in_delta(-Math.sqrt(0.5), pl["Q0"].to_f, 1e-9) # same as FreeCAD wrote for Wheel_L
    assert_in_delta Math.sqrt(0.5), pl["Q3"].to_f, 1e-9
    assert_in_delta Math::PI / 2, pl["A"].to_f, 1e-9
    assert_in_delta(-1.0, pl["Ox"].to_f, 1e-9)
    vis = REXML::XPath.first(root, "ObjectData/Object[@name='Ball__45']//Property[@name='Visibility']/Bool")
    assert_equal "false", vis.attributes["value"]
  end

  def test_save
    Dir.mktmpdir do |dir|
      doc = build
      path = doc.save(File.join(dir, "out", "t.FCStd"))
      Zip::File.open(path) do |zip|
        assert_equal "FreeCAD Document", zip.comment
        assert_equal %w[Document.xml Plate.Shape.brp Wheel.Shape.brp Ball__45.Shape.brp Plate001.Shape.brp],
                     zip.entries.map(&:name)
        zip.entries.each do |e|
          assert_equal 0, e.gp_flags & 0x8, "#{e.name}: sizes must be in the local header"
          assert_empty e.extra.to_s, "#{e.name}: no Zip64 extra field"
        end
        wheel = FreeCAD::Shape.from_brep(zip.read("Wheel.Shape.brp"))
        assert_in_delta doc["Wheel"].shape.volume, wheel.volume, 1e-9
        assert_in_delta 30.0, wheel.bound_box.center.z, 1e-6
      end
    end
  end
end
