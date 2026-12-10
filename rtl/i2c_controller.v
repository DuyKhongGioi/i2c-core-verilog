`default_nettype none
// I2C Master controller
module i2c_controller (
	input wire clk,
	input wire nrst,
	input wire wr_i2c,
	input wire [2:0] cmd,
	input wire tx8,
	input wire c_quarter,
	input wire c_half,
	input wire bit_is_8,
	
	output wire scl_out,
	output wire sda_out,
	output wire data_phase,
	output wire ready,
	output wire c_clr,
	output wire cmd_en,
	output wire bit_clr,
	output wire bit_cnt,
	output wire tx_load,
	output wire tx_shift,
	output wire rx_sample,
	output wire done_tick
	);

	localparam [2:0] START = 3'b000, WR = 3'b001, RD = 3'b010, STOP = 3'b011,
                     RESTART = 3'b100;

	localparam [3:0] IDLE = 4'b0000, START1 = 4'b0001, START2 = 4'b0010,
			 HOLD = 4'b0011, DATA1 = 4'b0100, DATA2 = 4'b0101, 
			 DATA3 = 4'b0110, DATA4 = 4'b0111, DATA_END = 4'b1000,
			 RESTART1 = 4'b1001, RESTART2 = 4'b1010, STOP1 = 4'b1011, 
			 STOP2 = 4'b1100;

	// STATE REGISTER
	reg [3:0] state_reg, state_next;
	always @(posedge clk or negedge nrst) begin
		if (!nrst) begin
			state_reg <= IDLE;
		end else begin
			state_reg <= state_next;
		end
	end
	// NEXT STATE LOGIC
	always @(*) begin
	state_next = state_reg;
		case (state_reg)
			IDLE:
				if (wr_i2c && (cmd == START)) begin
					state_next = START1;
				end else begin
					state_next = IDLE;
				end
			START1:
				if (c_half == 1'b1) begin
					state_next = START2;
				end else begin	
					state_next = START1;
				end
			START2:
				if (c_quarter == 1'b1) begin
					state_next = HOLD;
				end else begin
					state_next = START2;
				end
			HOLD:
				if (wr_i2c == 1'b1) begin
					if (cmd == START || cmd == RESTART) begin
						state_next = RESTART1;
					end else if (cmd == WR || cmd == RD) begin
						state_next = DATA1;
					end else if (cmd == STOP) begin
						state_next = STOP1;
					end
				end else begin
					state_next = HOLD;
				end
			DATA1: 
				if (c_quarter == 1'b1) begin
					state_next = DATA2;
				end else begin
					state_next = DATA1;
				end
			DATA2: 
				if (c_quarter == 1'b1) begin 
					state_next = DATA3;
				end else begin
					state_next = DATA2;
				end
			DATA3: 
				if (c_quarter == 1'b1) begin 
					state_next = DATA4;
				end else begin
					state_next = DATA3;
				end
			DATA4:
				if (c_quarter == 1'b1) begin
					if (bit_is_8 == 1'b1) begin
						state_next = DATA_END;
					end else if (bit_is_8 == 1'b0) begin
						state_next = DATA1;
					end
				end else begin
					state_next = DATA4;
				end
			DATA_END:
				if (c_quarter == 1'b1) begin
					state_next = HOLD;
				end else begin
					state_next = DATA_END;
				end
			RESTART1:
				if (c_quarter == 1'b1) begin
					state_next = RESTART2;
				end else begin
					state_next = RESTART1;
				end
			RESTART2:
				if (c_half == 1'b1) begin
					state_next = START1;
				end else begin
					state_next = RESTART2;
				end
			STOP1: 
				if (c_half == 1'b1) begin
					state_next = STOP2;
				end else begin
					state_next = STOP1;
				end
			STOP2:
				if (c_half == 1'b1) begin
					state_next = IDLE;
				end else begin
					state_next = STOP2;
				end
			default: state_next = IDLE;
		endcase
	end
	// MEALY OUTPUT
	assign c_clr = ((wr_i2c && (cmd == START)) && (state_reg == IDLE)) || 
				   (c_half == 1'b1 && state_reg == START1) ||
				   (c_quarter == 1'b1 && state_reg == START2) || 
				   (wr_i2c == 1'b1 && state_reg == HOLD) || 
				   (c_quarter == 1'b1 && state_reg == RESTART1) ||
				   (c_half == 1'b1 && state_reg == RESTART2) || 
				   (c_half == 1'b1 && state_reg == STOP1) ||
				   (c_half == 1'b1 && state_reg == STOP2) || 
				   (c_quarter == 1'b1 && state_reg == DATA1) || 
				   (c_quarter == 1'b1 && state_reg == DATA2) ||
				   (c_quarter == 1'b1 && state_reg == DATA3) ||
				   (c_quarter == 1'b1 && state_reg == DATA4);
	assign cmd_en = (wr_i2c == 1'b1 && state_reg == HOLD);
	assign bit_clr = (wr_i2c == 1'b1) && ((cmd == WR) || (cmd == RD)) && (state_reg == HOLD);
	assign tx_load = (wr_i2c == 1'b1) && ((cmd == WR) || (cmd == RD)) && (state_reg == HOLD);
	assign rx_sample = (c_quarter == 1'b1 && state_reg == DATA2);
	assign bit_cnt = (c_quarter && (bit_is_8 == 1'b0)) && (state_reg == DATA4);
	assign tx_shift = (c_quarter && (bit_is_8 == 1'b0)) && (state_reg == DATA4);
	assign done_tick = (c_quarter && bit_is_8) && (state_reg == DATA4);
	// MOORE OUTPUT
	assign ready = (state_reg == IDLE) || (state_reg == HOLD);
	assign data_phase = (state_reg == DATA1) || (state_reg == DATA2) || 
						(state_reg == DATA3) || (state_reg == DATA4);
	assign scl_out = (state_reg == IDLE) || (state_reg == START1) ||
					 (state_reg == RESTART2) || (state_reg == STOP1) ||
					 (state_reg == STOP2) || (state_reg == DATA2) ||
					 (state_reg == DATA3);
	assign sda_out = ((state_reg == DATA1) || (state_reg == DATA2) || (state_reg == DATA3) || (state_reg == DATA4)) 
					 ? tx8 : ((state_reg == IDLE) || (state_reg == RESTART1) || (state_reg == RESTART2) || (state_reg == STOP2))
					 ? 1'b1 : 1'b0;
endmodule
`default_nettype wire