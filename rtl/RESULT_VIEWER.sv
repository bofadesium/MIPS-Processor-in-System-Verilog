// After the program ends, shows the sorted values one at a time. Word 0 of the
// data memory has the number of values, and the values follow it.
module RESULT_VIEWER
(
	input  logic        clock, reset,
	input  logic        halted, next, back,

	output logic [7:0]  memory_address,
	input  logic [31:0] memory_data,

	output logic        valid,
	output logic [7:0]  index, // 1 is the first value
	output logic [31:0] value
);

	typedef enum logic [1:0] {RUNNING, READ_COUNT, SHOW} stateType;

	stateType   state;
	logic [7:0] count;

	assign memory_address = (state == SHOW) ? index : 8'd0;

	always_ff @(posedge clock)
	begin
		value <= memory_data;

		if(reset)
		begin
			state <= RUNNING;
			valid <= 1'b0;
			index <= 8'd1;
		end
		else
			case(state)
				RUNNING:
					if(halted)
						state <= READ_COUNT;

				READ_COUNT: // address 0 was there for more than a cycle
				begin
					count <= memory_data[7:0];
					state <= SHOW;
				end

				default:
				begin
					valid <= (count != 8'd0);
					if(next)
						index <= (index == count) ? 8'd1 : index + 8'd1;
					else if(back)
						index <= (index == 8'd1) ? count : index - 8'd1;
				end
			endcase
	end

endmodule
