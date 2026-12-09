# frozen_string_literal: true

require "zlib"

module FreeCAD
  # Writes a plain zip archive (deflate, no Zip64, no data descriptors), the
  # layout FreeCAD itself saves. FreeCAD reads .FCStd entries in order from
  # their local headers, so the sizes must be there and in 32-bit fields.
  class ZipWriter
    def initialize(time: Time.now)
      @entries = []
      @time = dos_time(time)
      @date = dos_date(time)
    end

    def add(name, data)
      data = data.b
      raw = Zlib::Deflate.new(Zlib::DEFAULT_COMPRESSION, -Zlib::MAX_WBITS)
      packed = raw.deflate(data, Zlib::FINISH)
      raw.close
      raise Error, "#{name}: too large for a zip without Zip64" if data.bytesize >= 0xFFFFFFFF

      @entries << { name: name.b, data: packed, crc: Zlib.crc32(data), size: data.bytesize }
      self
    end

    def to_s(comment: "")
      out = +"".b
      central = +"".b
      @entries.each do |e|
        offset = out.bytesize
        common = [20, 0, 8, @time, @date, e[:crc], e[:data].bytesize, e[:size], e[:name].bytesize, 0]
        out << [0x04034b50, *common].pack("VvvvvvVVVvv") << e[:name] << e[:data]
        central << [0x02014b50, (3 << 8) | 20, *common, 0, 0, 0, 0o100644 << 16, offset]
                   .pack("VvvvvvvVVVvvvvvVV") << e[:name]
      end
      comment = comment.b
      out << central
      out << [0x06054b50, 0, 0, @entries.size, @entries.size, central.bytesize, out.bytesize - central.bytesize,
              comment.bytesize].pack("VvvvvVVv") << comment
    end

    private

    def dos_time(t) = (t.hour << 11) | (t.min << 5) | (t.sec / 2)
    def dos_date(t) = ((t.year - 1980).clamp(0, 127) << 9) | (t.month << 5) | t.day
  end
end
