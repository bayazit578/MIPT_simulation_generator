require "open3"
require "rbconfig"
require "tmpdir"

FIXTURES = %w[clz li sysc st stp bne beq selc sti j ssat ld sbit add addi].freeze

def assemble(assembler, source, output)
  stdout, stderr, status = Open3.capture3(RbConfig.ruby, assembler, source, output)
  raise "assembly failed: #{stdout}#{stderr}" unless status.success?
  File.binread(output).unpack("L<*")
end

def prepare_fixture(source, destination, name)
  lines = File.readlines(source)
  # hw1 branch offsets start at the next word; Task2 starts at the current PC.
  lines.map! do |line|
    line.sub(/\A((?:beq|bne)\s+[^,]+,\s*[^,]+,\s*)(-?\d+)\s*\z/) do
      "#{$1}#{Integer($2, 10) + 1}\n"
    end
  end

  unless name == "sysc"
    fail_line = lines.index { |line| line.strip == "fail:" }
    raise "#{name}: missing fail label" unless fail_line
    success_line = (0...fail_line).to_a.reverse.find { |index| !lines[index].strip.empty? }
    raise "#{name}: missing success syscall" unless lines.fetch(success_line).strip.start_with?("sysc ")
    lines[success_line] = "j end\n"
    lines << "end:\n"
  end
  File.write(destination, lines.join)
end

def run_program(binary, words)
  Open3.capture3(binary, *words.map { |word| format("0x%08x", word) })
end

Dir.mktmpdir("toy-instruction-tests-") do |directory|
  generator = File.expand_path("../generate_interpreter.rb", __dir__)
  source = File.join(directory, "cpp_gen", "main.cpp")
  binary = File.join(directory, "interpreter")
  assembler = File.join(__dir__, "asm.rb")

  output, error, status = Open3.capture3(RbConfig.ruby, generator, chdir: directory)
  raise "generator failed: #{output}#{error}" unless status.success? && File.file?(source)

  output, error, status = Open3.capture3("g++", "-std=c++17", "-Wall", "-Wextra", "-pedantic", source, "-o", binary)
  raise "C++ compilation failed: #{output}#{error}" unless status.success?

  FIXTURES.each do |name|
    assembly_source = File.join(directory, "#{name}.asm")
    assembly_binary = File.join(directory, "#{name}.bin")
    prepare_fixture(File.join(__dir__, "asm", "#{name}.asm"), assembly_source, name)
    words = assemble(assembler, assembly_source, assembly_binary)

    if name == "sysc"
      # This interpreter reports system calls as traps; the first sysc in the
      # original fixture must stop execution before its later failure path.
      output, error, status = run_program(binary, words)
      raise "#{name}: expected the first system call to trap: #{output}#{error}" if status.success? || !error.include?("system call 0 (code 0)")
    else
      output, error, status = run_program(binary, words)
      expected_pc = "pc=#{words.length * 4}\n"
      unless status.success? && output.end_with?(expected_pc)
        raise "#{name}: expected successful completion at #{expected_pc.strip}, got #{output.inspect} #{error.inspect}"
      end
    end

    puts "PASS #{name}"
  end

  syscall_source = File.join(directory, "syscall_args.asm")
  File.write(syscall_source, "li x8, 93\nsysc 17\n")
  syscall_words = assemble(assembler, syscall_source, File.join(directory, "syscall_args.bin"))
  output, error, status = run_program(binary, syscall_words)
  raise "sysc: wrong number or code: #{output}#{error}" if status.success? || !error.include?("system call 93 (code 17)")
end

puts "15 instruction fixtures passed"
