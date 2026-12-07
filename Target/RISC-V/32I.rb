require_relative "encoding"
require_relative "regfile"
require_relative "../../Generic/builder"

# TOY ISA 2 instruction descriptions and semantics from Task2.pdf.
module ToyISA
    extend SimInfra

    Instruction(:CLZ, XReg(:rd), XReg(:rs1)) {
        encoding :TOY, [
            field(:prefix, 31, 26, 0), field(rd.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(:reserved, 15, 6, 0),
            field(:opcode, 5, 0, 0b100011)
        ]
        asm { "CLZ #{rd}, #{rs1}" }
        code { rd[]= clz(rs1) }
    }

    Instruction(:LI, XReg(:rd), Imm(:imm)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b111101), field(:reserved, 25, 21, 0),
            field(rd.name, 20, 16, :reg), field(imm.name, 15, 0, :imm)
        ]
        asm { "LI #{rd}, ##{imm}" }
        code { rd[]= imm }
    }

    # Signal a system call; X8 selects it, X0-X7 hold arguments.
    Instruction(:SYSCALL, Imm(:syscall_code, signed: false)) {
        encoding :TOY, [
            field(:prefix, 31, 26, 0), field(syscall_code.name, 25, 6, :imm),
            field(:opcode, 5, 0, 0b000111)
        ]
        asm { "SYSCALL" }
        code { system_call(read_register(8), syscall_code) }
    }

    # memory[X[base] + sign_extend(imm)] = X[rs1], with alignment check.
    Instruction(:ST, XReg(:rs1), XReg(:base), Imm(:imm)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b001010), field(base.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(:mode, 15, 14, 0),
            field(imm.name, 13, 0, :imm)
        ]
        asm { "ST #{rs1}, [#{base}, ##{imm}]" }
        code { store_word(base + imm, rs1) }
    }

    # Store X[rs1] and X[rs2] at address and address + 4.
    Instruction(:STP, XReg(:rs1), XReg(:rs2), XReg(:base), Imm(:offset)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b011110), field(base.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(rs2.name, 15, 11, :reg),
            field(offset.name, 10, 0, :imm)
        ]
        asm { "STP #{rs1}, #{rs2}, #{offset}(#{base})" }
        code {
            address = base + offset
            store_word(address, rs1)
            store_word(address + 4, rs2)
        }
    }

    # If X[rs1] != X[rs2], PC += sign_extend(offset) << 2; else PC += 4.
    Instruction(:BNE, XReg(:rs1), XReg(:rs2), Imm(:offset)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b001011), field(rs1.name, 25, 21, :reg),
            field(rs2.name, 20, 16, :reg), field(offset.name, 15, 0, :imm)
        ]
        asm { "BNE #{rs1}, #{rs2}, ##{offset}" }
        code { branch_not_equal(rs1, rs2, offset << 2) }
    }

    # If X[rs1] == X[rs2], PC += sign_extend(offset) << 2; else PC += 4.
    Instruction(:BEQ, XReg(:rs1), XReg(:rs2), Imm(:offset)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b110110), field(rs1.name, 25, 21, :reg),
            field(rs2.name, 20, 16, :reg), field(offset.name, 15, 0, :imm)
        ]
        asm { "BEQ #{rs1}, #{rs2}, ##{offset}" }
        code { branch_equal(rs1, rs2, offset << 2) }
    }

    # X[rd] = max(X[rs1], X[rs2]).
    Instruction(:SELC, XReg(:rd), XReg(:rs1), XReg(:rs2)) {
        encoding :TOY, [
            field(:prefix, 31, 26, 0), field(rd.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(rs2.name, 15, 11, :reg),
            field(:reserved, 10, 6, 0), field(:opcode, 5, 0, 0b001111)
        ]
        asm { "SELC #{rd}, #{rs1}, #{rs2}" }
        code { rd[]= max(rs1, rs2) }
    }

    # Store like ST, then update X[base] to the computed address.
    Instruction(:"ST!", XReg(:rs1), XReg(:base), Imm(:imm)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b101001), field(base.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(:mode, 15, 14, 1),
            field(imm.name, 13, 0, :imm)
        ]
        asm { "ST #{rs1}, [#{base}, ##{imm}]!" }
        code {
            address = base + imm
            store_word(address, rs1)
            base[]= address
        }
    }

    # PC = (PC & 0xF0000000) | (instr_index << 2).
    Instruction(:J, Imm(:instr_index, signed: false)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b000110),
            field(instr_index.name, 25, 0, :imm)
        ]
        asm { "J #{instr_index}" }
        code { jump((pc & 0xf0000000) | (instr_index << 2)) }
    }

    # X[rd] = signed_saturate(X[rs], imm5).
    Instruction(:SSAT, XReg(:rd), XReg(:rs1), Imm(:imm5, signed: false)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b101011), field(rd.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(imm5.name, 15, 11, :imm),
            field(:reserved, 10, 0, 0)
        ]
        asm { "SSAT #{rd}, #{rs1}, ##{imm5}" }
        code { rd[]= signed_saturate(rs1, imm5) }
    }

    # X[rd] = memory[X[base] + sign_extend(imm)], with alignment check.
    Instruction(:LD, XReg(:rd), XReg(:base), Imm(:imm)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b001001), field(base.name, 25, 21, :reg),
            field(rd.name, 20, 16, :reg), field(:mode, 15, 14, 0),
            field(imm.name, 13, 0, :imm)
        ]
        asm { "LD #{rd}, [#{base}, ##{imm}]" }
        code { rd[]= load_word(base + imm) }
    }

    # X[rd] = 1 << imm5;
    Instruction(:SBIT, XReg(:rd), XReg(:rs1), Imm(:imm5, signed: false)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b000100), field(rd.name, 25, 21, :reg),
            field(rs1.name, 20, 16, :reg), field(imm5.name, 15, 11, :imm),
            field(:reserved, 10, 0, 0)
        ]
        asm { "SBIT #{rd}, #{rs1}, ##{imm5}" }
        code { rd[]= shl(1, imm5) }
    }

    # X[rd] = X[rs1] + X[rs2].
    Instruction(:ADD, XReg(:rd), XReg(:rs1), XReg(:rs2)) {
        encoding :TOY, [
            field(:prefix, 31, 26, 0), field(rs1.name, 25, 21, :reg),
            field(rs2.name, 20, 16, :reg), field(rd.name, 15, 11, :reg),
            field(:reserved, 10, 6, 0), field(:opcode, 5, 0, 0b000011)
        ]
        asm { "ADD #{rd}, #{rs1}, #{rs2}" }
        code { rd[]= rs1 + rs2 }
    }

    # X[rd] = X[rs1] + sign_extend(imm).
    Instruction(:ADDI, XReg(:rd), XReg(:rs1), Imm(:imm)) {
        encoding :TOY, [
            field(:opcode, 31, 26, 0b011100), field(rs1.name, 25, 21, :reg),
            field(rd.name, 20, 16, :reg), field(imm.name, 15, 0, :imm)
        ]
        asm { "ADDI #{rd}, #{rs1}, ##{imm}" }
        code { rd[]= rs1 + imm }
    }
end
