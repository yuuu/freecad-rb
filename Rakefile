# frozen_string_literal: true

require "bundler/gem_tasks"
require "rake/testtask"
require "rake/extensiontask"

Rake::ExtensionTask.new("freecad_ext") do |ext|
  ext.ext_dir = "ext/freecad"
  ext.lib_dir = "lib/freecad"
end

Rake::TestTask.new(:test) do |t|
  t.libs << "lib" << "test"
  t.test_files = FileList["test/**/*_test.rb"]
end

task test: :compile
task default: :test
