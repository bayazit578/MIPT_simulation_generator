require_relative "base"
require_relative "var"

module SimInfra
    class Scope
        include GlobalCounter
        attr_reader :tree, :vars, :parent
        def initialize(parent); @tree = []; @vars = {}; end

        def var(name, type)
            @vars[name] = SimInfra::Var.new(self, name, type)
            instance_eval "def #{name.to_s}(); return @vars[:#{name.to_s}]; end"
            stmt :new_var, [@vars[name]]
        end

        def add_var(name, type); var(name, type); self; end

        def resolve_const(what)
            return what if (what.class== Var) or (what.class== Constant)
            return Constant.new(self, "const_#{next_counter}", what) if (what.class== Integer)
        end

        def binOp(a,b, op);
            a = resolve_const(a); b = resolve_const(b)

            stmt op, [tmpvar(:i32), a, b]
        end

        def unary_op(value, op)
            value = resolve_const(value)
            stmt op, [tmpvar(value.type), value]
        end

        def add(a,b); binOp(a,b, :add); end
        def sub(a,b); binOp(a,b, :sub); end
        def bit_and(a,b); binOp(a,b, :bit_and); end
        def bit_or(a,b); binOp(a,b, :bit_or); end
        def shl(a,b); binOp(a,b, :shl); end
        def clz(value); unary_op(value, :clz); end
        def max(a,b); binOp(a,b, :max); end
        def signed_saturate(value, width); binOp(value, width, :signed_saturate); end
        def load_word(address); unary_op(address, :load_word); end
        def store_word(address, value); stmt(:store_word, [resolve_const(address), resolve_const(value)]); end
        def branch_equal(left, right, displacement)
            stmt(:branch_equal, [resolve_const(left), resolve_const(right), resolve_const(displacement)])
        end
        def branch_not_equal(left, right, displacement)
            stmt(:branch_not_equal, [resolve_const(left), resolve_const(right), resolve_const(displacement)])
        end
        def jump(address); stmt(:jump, [resolve_const(address)]); end
        def system_call(number, code); stmt(:system_call, [resolve_const(number), resolve_const(code)]); end

        def pc
            stmt(:getpc, [tmpvar(:i32)])
        end

        def read_register(index)
            stmt(:getreg_index, [tmpvar(:i32), resolve_const(index)])
        end

        private def tmpvar(type); var("_tmp#{next_counter}".to_sym, type); end
        def stmt(name, operands, attrs= nil);
            @tree << IrStmt.new(name, operands, attrs); operands[0]
        end
    end
end
