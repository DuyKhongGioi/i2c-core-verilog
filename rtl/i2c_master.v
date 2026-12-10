// bo dieu khien I2C master, lenh start/write/read/stop/restart.
`default_nettype none
module i2c_master (
    input  wire        clk,
    input  wire        nrst,
    input  wire [7:0]  din,               // byte ghi; din[0] la ACK khi doc
    input  wire [2:0]  cmd,
    input  wire [15:0] dvsr,              // moi phan tu dai dvsr+1 chu ky
    input  wire        wr_i2c,            // xung ghi lenh
    output wire        scl,               // open-drain: 0 hoac Z
    inout  wire        sda,               // open-drain: 0 hoac Z
    output wire        ready,             // o IDLE hoac HOLD
    output wire        done_tick,         // xong 9 bit cua lenh doc/ghi
    output wire        ack,               // bit thu 9 nhan duoc
    output wire [7:0]  dout               // byte doc duoc
);

    // Viet mach o day.
    wire tx8, c_quarter, c_half, bit_is_8, scl_out, sda_out, data_phase, 
         c_clr, cmd_en, bit_clr, bit_cnt,tx_load, tx_shift, rx_sample;
    i2c_datapath u_dtp (
	.clk(clk),
	.nrst(nrst),
	.cmd(cmd),
	.tx8(tx8),
	.c_quarter(c_quarter),
	.c_half(c_half),
	.bit_is_8(bit_is_8),
	
	.din(din),
	.dvsr(dvsr),
	.scl_out(scl_out),
	.sda_out(sda_out),
	.data_phase(data_phase),
	.c_clr(c_clr),
	.cmd_en(cmd_en),
	.bit_clr(bit_clr),
	.bit_cnt(bit_cnt),
	.tx_load(tx_load),
	.tx_shift(tx_shift),
	.rx_sample(rx_sample),
	.scl(scl),
	.sda(sda),
	.ack(ack),
	.dout(dout)
	);

    i2c_controller u_ctrl(
	.clk(clk),
	.nrst(nrst),
	.wr_i2c(wr_i2c),
	.cmd(cmd),
	.tx8(tx8),
	.c_quarter(c_quarter),
	.c_half(c_half),
	.bit_is_8(bit_is_8),
	
	.scl_out(scl_out),
	.sda_out(sda_out),
	.data_phase(data_phase),
	.ready(ready),
	.c_clr(c_clr),
	.cmd_en(cmd_en),
	.bit_clr(bit_clr),
	.bit_cnt(bit_cnt),
	.tx_load(tx_load),
	.tx_shift(tx_shift),
	.rx_sample(rx_sample),
	.done_tick(done_tick)
	);

endmodule
`default_nettype wire
