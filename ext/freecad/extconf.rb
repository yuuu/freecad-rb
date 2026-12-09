# frozen_string_literal: true

require "mkmf-rice"

# OpenCASCADE (OCCT) headers and libraries. Debian/Ubuntu:
#   apt install libocct-foundation-dev libocct-modeling-data-dev libocct-modeling-algorithms-dev
# Elsewhere: gem install freecad-rb -- --with-occt-include=DIR --with-occt-lib=DIR
default_inc = ["/usr/include/opencascade", "/usr/local/include/opencascade", "/opt/homebrew/include/opencascade"]
inc, = dir_config("occt")
unless inc
  inc = default_inc.find { File.directory?(_1) }
  $INCFLAGS << " -I#{inc}" if inc
end

unless have_header("BRepPrimAPI_MakeBox.hxx")
  abort <<~MSG
    OpenCASCADE headers not found.
    Install OCCT (Debian/Ubuntu: libocct-foundation-dev libocct-modeling-data-dev
    libocct-modeling-algorithms-dev) or pass --with-occt-include=DIR --with-occt-lib=DIR.
  MSG
end

%w[TKernel TKMath TKG2d TKG3d TKGeomBase TKBRep TKGeomAlgo TKTopAlgo TKPrim
   TKBO TKShHealing TKMesh TKFillet].each do |name|
  have_library(name) or abort "OpenCASCADE library #{name} not found"
end

$CXXFLAGS << " -std=c++17 -O2 -Wno-deprecated-declarations"

create_makefile("freecad/freecad_ext")
