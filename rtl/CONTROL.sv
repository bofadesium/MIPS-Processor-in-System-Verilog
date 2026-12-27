// ID stage decoder. An instruction it does not know, or one that is not valid
// (flushed), gets all zeros, which does nothing.
module CONTROL
(
	input  logic       Valid,
	input  logic [5:0] Op, Funct,

	output logic       RegWrite, MemtoReg, MemWrite,
	output logic       BranchEq, BranchNe,
	output logic       ALUSrc, RegDst,
	output logic [2:0] ALUControl
);

	localparam logic [5:0] R_TYPE = 6'h00, BEQ = 6'h04, BNE = 6'h05, ADDI = 6'h08, LW = 6'h23, SW = 6'h2B;
	localparam logic [5:0] F_ADD  = 6'h20, F_SUB = 6'h22, F_SLT = 6'h2A;
	localparam logic [2:0] ALU_ADD = 3'b010, ALU_SUB = 3'b110, ALU_SLT = 3'b111;

	always_comb
	begin
		RegWrite   = 1'b0;
		MemtoReg   = 1'b0;
		MemWrite   = 1'b0;
		BranchEq   = 1'b0;
		BranchNe   = 1'b0;
		ALUSrc     = 1'b0;
		RegDst     = 1'b0;
		ALUControl = ALU_ADD;

		if(Valid)
		begin
			case(Op)
				R_TYPE:
				begin
					RegDst = 1'b1;
					case(Funct)
						F_ADD: begin RegWrite = 1'b1; ALUControl = ALU_ADD; end
						F_SUB: begin RegWrite = 1'b1; ALUControl = ALU_SUB; end
						F_SLT: begin RegWrite = 1'b1; ALUControl = ALU_SLT; end
						default: ;
					endcase
				end

				ADDI: begin RegWrite = 1'b1; ALUSrc = 1'b1; end
				LW:   begin RegWrite = 1'b1; ALUSrc = 1'b1; MemtoReg = 1'b1; end
				SW:   begin MemWrite = 1'b1; ALUSrc = 1'b1; end
				BEQ:  begin BranchEq = 1'b1; ALUControl = ALU_SUB; end
				BNE:  begin BranchNe = 1'b1; ALUControl = ALU_SUB; end
				default: ;
			endcase
		end
	end

endmodule
