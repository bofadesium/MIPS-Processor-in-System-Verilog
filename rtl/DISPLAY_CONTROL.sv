// Chooses what the eight digits show.
//   loading: address (2 digits), memory (I or d), half (H or L), switches (4)
//   running: number of the value (2 digits), 2 blanks, the value (4)
module DISPLAY_CONTROL
(
	input  logic        clock,
	input  logic        load_mode,

	input  logic        select_data, lower,
	input  logic [7:0]  load_address,
	input  logic [15:0] switches,

	input  logic        valid, show_upper,
	input  logic [7:0]  index,
	input  logic [31:0] value,

	output logic [7:0][4:0] digit // see SEVEN_SEGMENT for the codes
);

	localparam logic [4:0] BLANK = 5'h10, DASH = 5'h11, LETTER_H = 5'h12, LETTER_L = 5'h13, LETTER_I = 5'h01, LETTER_D = 5'h0D;

	logic [15:0] number;

	assign number = load_mode ? switches : (show_upper ? value[31:16] : value[15:0]);

	always_ff @(posedge clock)
	begin
		for(int i = 0; i < 4; i++)
			digit[i] <= (load_mode || valid) ? {1'b0, number[4*i +: 4]} : DASH;

		if(load_mode)
		begin
			digit[7] <= {1'b0, load_address[7:4]};
			digit[6] <= {1'b0, load_address[3:0]};
			digit[5] <= select_data ? LETTER_D : LETTER_I;
			digit[4] <= lower ? LETTER_L : LETTER_H;
		end
		else
		begin
			digit[7] <= valid ? {1'b0, index[7:4]} : DASH;
			digit[6] <= valid ? {1'b0, index[3:0]} : DASH;
			digit[5] <= BLANK;
			digit[4] <= BLANK;
		end
	end

endmodule
