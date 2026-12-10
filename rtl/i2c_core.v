// Bai 4.2: loi I2C master gan vao slot interface.

module i2c_core (
    input  wire        clk,
    input  wire        nrst,
    // slot interface
    input  wire        cs,
    input  wire        read,
    input  wire        write,
    input  wire [4:0]  addr,
    input  wire [31:0] wr_data,
    output wire [31:0] rd_data,
    // external wires
    output wire        i2c_scl,
    inout  wire        i2c_sda
);

    // Viet mach o day.

    // Write core decode
    // register core offset 0
    wire wr_dvsr = cs && write && (addr[0] == 1'b0);
    // register core offset 1
    wire wr_i2c = cs && write && (addr[0] == 1'b1);
    wire [2:0] cmd = wr_data[10:8];
    wire [7:0] din = wr_data[7:0];
    // Divisor register
    reg [15:0] dvsr_reg;
    wire [15:0] dvsr;
    always @ (posedge clk or negedge nrst) begin 
        if (!nrst) begin 
            dvsr_reg <= 16'd250;
        end else if (wr_dvsr == 1'b1) begin
            dvsr_reg <= wr_data[15:0];
        end
    end
    assign dvsr = dvsr_reg;
    // Read core
    wire [7:0] dout;
    wire ack, ready;
    wire rd_en = cs && read;
    i2c_master u_i2c(
    .clk(clk),
    .nrst(nrst),
    .din(din),               // byte ghi; din[0] la ACK khi doc
    .cmd(cmd),
    .dvsr(dvsr),              // moi phan tu dai dvsr+1 chu ky
    .wr_i2c(wr_i2c),            // xung ghi lenh
    .scl(i2c_scl),               // open-drain: 0 hoac Z
    .sda(i2c_sda),               // open-drain: 0 hoac Z
    .ready(ready),             // o IDLE hoac HOLD
    .done_tick(),         // xong 9 bit cua lenh doc/ghi -- left unwire
    .ack(ack),               // bit thu 9 nhan duoc
    .dout(dout)              // byte doc duoc
);
    assign rd_data = rd_en ? {22'b0, ack, ready, dout} : 32'b0;

endmodule
