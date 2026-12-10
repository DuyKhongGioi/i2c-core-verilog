`default_nettype none 
module i2c_datapath (
	input wire clk,
	input wire nrst,
	input wire [2:0] cmd,
	output wire tx8,
	output wire c_quarter,
	output wire c_half,
	output wire bit_is_8,
	
	input wire [7:0] din,
	input wire [15:0] dvsr,
	input wire scl_out,
	input wire sda_out,
	input wire data_phase,
	input wire c_clr,
	input wire cmd_en,
	input wire bit_clr,
	input wire bit_cnt,
	input wire tx_load,
	input wire tx_shift,
	input wire rx_sample,
	output wire scl,
	inout wire sda,
	output wire ack,
	output wire [7:0] dout
	);

    localparam [2:0] WR = 3'b001, RD = 3'b010;

    // two counters
    //c counter
    reg [15:0] c_reg;
    wire [15:0] c_next;
    always @(posedge clk or negedge nrst) begin 
        if (!nrst) begin
            c_reg <= 0;
        end else if (c_clr == 1'b1) begin
            c_reg <= 0;
        end else begin 
            c_reg <= c_next;
        end
    end
    assign c_next = c_reg + 1;
    assign c_quarter = (c_reg == dvsr);
    assign c_half = (c_reg == {dvsr[14:0], 1'b0});
    // bit counter 
    reg [3:0] b_reg;
    wire [3:0] b_next;
    always @(posedge clk or negedge nrst) begin 
        if (!nrst) begin
            b_reg <= 0;
        end else if (bit_clr == 1'b1) begin
            b_reg <= 0;
        end else if (bit_cnt == 1'b1) begin 
            b_reg <= b_next;
        end
    end
    assign b_next = b_reg + 1;
    assign bit_is_8 = (b_reg == 4'd8);

    // transmission registers
    //tx
    reg [8:0] tx_reg;
    wire [8:0] tx_next;
    always @(posedge clk or negedge nrst) begin
        if (nrst == 1'b0) begin
            tx_reg <= 0;
        end else if (tx_load) begin 
            tx_reg <= {din, din[0]};
        end else if (tx_shift) begin 
            tx_reg <= {tx_next[7:0], 1'b0};
        end
    end
    assign tx_next = tx_reg;
    assign tx8 = tx_reg[8];
    //rx
    //synchronizer 2FF
    reg [1:0] sda_s;
    always @(posedge clk or negedge nrst) begin 
        if (!nrst) begin 
            sda_s <= 2'b11;
        end else begin 
            sda_s[0] <= sda;
            sda_s[1] <= sda_s[0];
	end
    end
    reg [8:0] rx_reg;
    wire [8:0] rx_next;
    always @(posedge clk or negedge nrst) begin
        if (nrst == 1'b0) begin
            rx_reg <= 0;
        end else if (rx_sample == 1'b1) begin 
            rx_reg <= {rx_next[7:0], sda_s[1]};
        end
    end
    assign rx_next = rx_reg;

    // command register
    reg [2:0] cmd_reg;
    always @(posedge clk or negedge nrst) begin 
        if (!nrst) begin 
            cmd_reg <= 0;
        end else if (cmd_en) begin
            cmd_reg <= cmd;
        end
    end

    // i2c output registers
    //scl
    reg scl_reg;
    always @(posedge clk or negedge nrst) begin 
        if (!nrst) begin 
            scl_reg <= 1;
        end else begin
            scl_reg <= scl_out;
        end
    end
    //sda
    reg sda_reg;
    always @(posedge clk or negedge nrst) begin 
        if (!nrst) begin 
            sda_reg <= 1;
        end else begin
            sda_reg <= sda_out;
        end
    end

    // direction of transaction
    wire slave_in; 
    assign slave_in = data_phase && ((cmd_reg == RD && b_reg < 8) || (cmd_reg == WR && b_reg == 8));
    
    // i2c output 
    assign scl = (scl_reg == 1'b0) ? 1'b0 : 1'bz;
    assign sda = (sda_reg || slave_in) ? 1'bz : 1'b0;
    assign dout = rx_reg[8:1];
    assign ack = rx_reg[0];


endmodule 
`default_nettype wire
