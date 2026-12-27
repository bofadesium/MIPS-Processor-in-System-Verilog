module EX_MEM
(
	input  logic        clock, reset, flush,

	input  logic        RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE, ZeroE,
	input  logic [31:0] ALUResultE, WriteDataE, PCBranchE,
	input  logic [4:0]  WriteRegE,

	output logic        RegWriteM, MemtoRegM, MemWriteM, BranchEqM, BranchNeM, ZeroM,
	output logic [31:0] ALUOutM, WriteDataM, PCBranchM,
	output logic [4:0]  WriteRegM
);

	always_ff @(posedge clock)
	begin
		if(reset || flush)
			{RegWriteM, MemtoRegM, MemWriteM, BranchEqM, BranchNeM} <= '0;
		else
			{RegWriteM, MemtoRegM, MemWriteM, BranchEqM, BranchNeM} <=
				{RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE};

		ZeroM      <= ZeroE;
		ALUOutM    <= ALUResultE;
		WriteDataM <= WriteDataE;
		PCBranchM  <= PCBranchE;
		WriteRegM  <= WriteRegE;
	end

endmodule
