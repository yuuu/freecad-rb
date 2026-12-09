# frozen_string_literal: true

require_relative "lib/freecad/version"

Gem::Specification.new do |spec|
  spec.name = "freecad-rb"
  spec.version = FreeCAD::VERSION
  spec.authors = ["Yuhei Okazaki"]
  spec.summary = "Build solid models in Ruby and save them as FreeCAD documents"
  spec.description = "Solid modeling on OpenCASCADE (the kernel FreeCAD uses) from Ruby: primitives, " \
                     "booleans, STL export, and .FCStd documents that FreeCAD opens, without FreeCAD itself."
  spec.homepage = "https://github.com/yuuu/freecad-rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*.rb", "ext/**/*.{rb,cpp}", "examples/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]
  spec.extensions = ["ext/freecad/extconf.rb"]

  spec.add_dependency "rice", "~> 4.12"
end
