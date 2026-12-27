// MEM/WB pipeline register. ReadDataW is in DATA_MEMORY's output register.
module MEM_WB
(
	input  logic        clock, reset,

	input  logic        RegWriteM, MemtoRegM,
	input  logic [31:0] ALUOutM,
	input  logic [4:0]  WriteRegM,

	output logic        RegWriteW, MemtoRegW,
	output logic [31:0] ALUOutW,
	output logic [4:0]  WriteRegW
);

	always_ff @(posedge clock)
	begin
		if(reset)
			{RegWriteW, MemtoRegW} <= '0;
		else
			{RegWriteW, MemtoRegW} <= {RegWriteM, MemtoRegM};

		ALUOutW   <= ALUOutM;
		WriteRegW <= WriteRegM;
	end

endmodule
