// 32 registers of 32 bits. Register 0 always reads 0. A register that is
// written in this cycle can be read in the same cycle (WB to ID forwarding).
module REGISTERS
(
	input  logic        clock, reset,
	input  logic        register_write,
	input  logic [4:0]  read_register_one, read_register_two, write_register,
	input  logic [31:0] write_data,

	output logic [31:0] read_data_one, read_data_two
);

	logic [31:0] register [31:0];

	always_ff @(posedge clock)
	begin
		if(reset)
			for(int i = 0; i < 32; i++)
				register[i] <= 32'd0;
		else if(register_write && write_register != 5'd0)
			register[write_register] <= write_data;
	end

	logic bypass_one, bypass_two;

	assign bypass_one = register_write && write_register != 5'd0 && write_register == read_register_one;
	assign bypass_two = register_write && write_register != 5'd0 && write_register == read_register_two;

	assign read_data_one = bypass_one ? write_data : register[read_register_one];
	assign read_data_two = bypass_two ? write_data : register[read_register_two];

endmodule
