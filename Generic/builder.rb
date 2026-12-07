require_relative "scope"

# Basics
module SimInfra
  def assert(condition, msg = nil); raise msg if !condition; end

  @@instructions = []
  def self.instructions; @@instructions; end
  InstructionInfo= Struct.new(:name, :fields, :format, :code, :args, :asm)

  class InstructionInfoBuilder
    def initialize(name, *args);
      @info = InstructionInfo.new(name)
      @info.args = args
      @info.asm = nil
      args.each do |arg|
        define_singleton_method(arg.name) { arg }
      end
    end
    def encoding(format, fields); @info.fields = fields; @info.format = format; end

    def asm(&block)
      @info.asm = instance_eval(&block)
    end

    attr_reader :info
  end

  def Instruction(name, *args, &block)
    bldr = InstructionInfoBuilder.new(name, *args)
    bldr.instance_eval &block
    @@instructions << bldr.info
    nil # only for debugging in IRB
  end
end

module SimInfra
  class InstructionInfoBuilder
    include SimInfra

    def code(&block)
      @info.code = scope = Scope.new(nil) # root scope
      @info.args.each do |arg|
        scope.add_var(arg.name, :i32)
        if arg.respond_to?(:read?)
          scope.stmt(:getreg, [scope.vars.fetch(arg.name), arg]) if arg.read?
        elsif arg.respond_to?(:signed)
          scope.stmt(:getimm, [scope.vars.fetch(arg.name), arg], signed: arg.signed)
        else
          raise ArgumentError, "unsupported operand #{arg.name}"
        end
      end
      scope.instance_eval(&block)
      assigned = scope.tree.select { |statement| statement.name == :let }
                           .map { |statement| statement.oprnds.first.name }
      @info.args.each do |arg|
        if arg.respond_to?(:write?) && assigned.include?(arg.name)
          scope.stmt(:setreg, [arg, scope.vars.fetch(arg.name)])
        end
      end
    end
  end
end
