module SimInfra
    class XReg
        attr_reader :name
        def initialize(name)
            @name = name
        end

        def read?; @name != :rd; end
        def write?; @name == :rd; end

        # String representation for asm output
        def to_s
            @name.to_s
        end
    end

    class Imm
        attr_reader :name, :signed
        def initialize(name, signed: true)
            @name = name
            @signed = signed
        end

        def to_s
            @name.to_s
        end
    end

    def XReg(name); XReg.new(name); end
    def Imm(name, signed: true); Imm.new(name, signed: signed); end
end
