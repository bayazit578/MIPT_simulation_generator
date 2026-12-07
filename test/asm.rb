# Assemble the TOY ISA programs into little-endian 32-bit instruction words.
# The field table follows the assembler used in hw1_interpreter, with field
# positions and the ST! mode updated to match Target/RISC-V/32I.rb.
INSTR_INFO = {
  clz:  { opcode: [0b100011, 0],  fields: [[:reg, 21, 5], [:reg, 16, 5]] },
  li:   { opcode: [0b111101, 26], fields: [[:reg, 16, 5], [:imm, 0, 16]] },
  sysc: { opcode: [0b000111, 0],  fields: [[:imm, 6, 20]] },
  st:   { opcode: [0b001010, 26], fields: [[:reg, 16, 5], [:reg, 21, 5], [:imm, 0, 14]] },
  stp:  { opcode: [0b011110, 26], fields: [[:reg, 16, 5], [:reg, 11, 5], [:imm, 0, 11], [:reg, 21, 5]] },
  bne:  { opcode: [0b001011, 26], fields: [[:reg, 21, 5], [:reg, 16, 5], [:imm, 0, 16]] },
  beq:  { opcode: [0b110110, 26], fields: [[:reg, 21, 5], [:reg, 16, 5], [:imm, 0, 16]] },
  selc: { opcode: [0b001111, 0],  fields: [[:reg, 21, 5], [:reg, 16, 5], [:reg, 11, 5]] },
  sti:  { opcode: [0b101001, 26], fields: [[:reg, 16, 5], [:reg, 21, 5], [:imm, 0, 14]], fixed: 1 << 14 },
  j:    { opcode: [0b000110, 26], fields: [[:imm, 0, 26]] },
  ssat: { opcode: [0b101011, 26], fields: [[:reg, 21, 5], [:reg, 16, 5], [:imm, 11, 5]] },
  ld:   { opcode: [0b001001, 26], fields: [[:reg, 16, 5], [:reg, 21, 5], [:imm, 0, 14]] },
  sbit: { opcode: [0b000100, 26], fields: [[:reg, 21, 5], [:reg, 16, 5], [:imm, 11, 5]] },
  add:  { opcode: [0b000011, 0],  fields: [[:reg, 11, 5], [:reg, 21, 5], [:reg, 16, 5]] },
  addi: { opcode: [0b011100, 26], fields: [[:reg, 16, 5], [:reg, 21, 5], [:imm, 0, 16]] }
}.freeze

class Assembler
  def initialize(out_file)
    @file = File.open(out_file, "wb")
  end

  def insert_field(base, value, offset, width)
    raise ArgumentError, "invalid offset" if offset < 0
    raise ArgumentError, "invalid width" if width <= 0

    field_mask = (1 << width) - 1
    raise RangeError, "#{value} doesn't fit in field" unless value.between?(0, field_mask)

    shifted_mask = field_mask << offset
    (base & ~shifted_mask) | ((value & field_mask) << offset)
  end

  INSTR_INFO.each do |mnemonic, info|
    define_method(mnemonic) do |*args|
      raise ArgumentError, "#{mnemonic} expects #{info[:fields].length} operands" unless args.length == info[:fields].length

      opcode, opcode_offset = info.fetch(:opcode)
      instr_code = insert_field(info.fetch(:fixed, 0), opcode, opcode_offset, 6)
      info.fetch(:fields).zip(args).each do |(type, offset, width), arg|
        value = type == :reg ? Integer(arg.delete_prefix("x"), 10) : Integer(arg, 10) & ((1 << width) - 1)
        instr_code = insert_field(instr_code, value, offset, width)
      end
      write_binary(instr_code)
    end
  end

  def write_binary(data)
    @file.write([data].pack("L<"))
  end

  def assemble(path)
    instructions = []
    labels = {}
    File.foreach(path) do |source_line|
      line = source_line.split("#", 2).first.strip
      next if line.empty?
      if line.end_with?(":")
        labels[line.delete_suffix(":")] = instructions.length
      else
        mnemonic, text = line.split(/\s+/, 2)
        raise ArgumentError, "missing operands: #{line}" unless text
        args = text.split(",").map(&:strip)
        if %w[ld st].include?(mnemonic)
          args[1] = args[1].delete_prefix("[")
          args[2] = args[2].delete_suffix("]")
        elsif mnemonic == "stp"
          offset, base = args.fetch(2).split("(", 2)
          args[2] = offset
          args[3] = base.delete_suffix(")")
        end
        instructions << [mnemonic, args]
      end
    end

    instructions.each do |mnemonic, args|
      args[0] = labels.fetch(args[0]).to_s if mnemonic == "j" && labels.key?(args[0])
      public_send(mnemonic, *args)
    end
  end

  def close
    @file.close unless @file.closed?
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby test/asm.rb SOURCE.asm OUTPUT.bin" unless ARGV.length == 2
  assembler = Assembler.new(ARGV[1])
  begin
    assembler.assemble(ARGV[0])
  ensure
    assembler.close
  end
end
