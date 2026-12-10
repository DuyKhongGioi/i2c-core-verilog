`timescale 1ns/1ps
// Testbench tu kiem cho i2c_core: CPU model chay driver; slave la mo hinh ADT7420
// (slave BFM cua Bai 4.1 voi dia chi 0x4B va bang thanh ghi cua ADT7420).
module tb_i2c_core;
    reg         clk = 1'b0;
    reg         nrst;
    reg         cs, read, write, mon_en;
    reg  [4:0]  addr;
    reg  [31:0] wr_data;
    wire [31:0] rd_data;
    wire        scl, sda;

    always #5 clk = ~clk;

    pullup (scl);
    pullup (sda);
    i2c_core dut (.clk(clk), .nrst(nrst), .cs(cs), .read(read), .write(write),
                  .addr(addr), .wr_data(wr_data), .rd_data(rd_data),
                  .i2c_scl(scl), .i2c_sda(sda));
    i2c_slave_bfm #(.ADDR(7'h4b)) adt (.scl(scl), .sda(sda));
    i2c_monitor mon (.en(mon_en), .scl(scl), .sda(sda));

    integer cyc, n_loi, n_doc, n_gd;
    reg [8*20-1:0] pha;

    task loi;
        input [8*48-1:0] s;
        begin
            if (n_loi < 12) $display("LOI pha %0s, chu ky %0d: %0s", pha, cyc, s);
            n_loi = n_loi + 1;
        end
    endtask

    always @(posedge clk) cyc = cyc + 1;

    // Chu ky scl ngan nhat (hai suon len lien tiep trong mot byte).
    real t_len, ck_min;
    always @(posedge scl) begin
        if (t_len > 0.0 && $realtime - t_len < ck_min) ck_min = $realtime - t_len;
        t_len = $realtime;
    end

    //------------------------------------------------------------------ CPU model
    task bus_wr;
        input [4:0]  a;
        input [31:0] v;
        begin
            @(negedge clk);
            cs = 1'b1; write = 1'b1; read = 1'b0; addr = a; wr_data = v;
            @(posedge clk);
            #1 cs = 1'b0; write = 1'b0; wr_data = 32'd0;
        end
    endtask

    task bus_rd;
        input  [4:0]  a;
        output [31:0] v;
        begin
            @(negedge clk);
            cs = 1'b1; read = 1'b1; write = 1'b0; addr = a;
            @(posedge clk);
            v = rd_data;
            n_doc = n_doc + 1;
            if (v[31:10] !== 22'd0) loi("bit 31..10 cua thanh ghi doc phai bang 0");
            #1 cs = 1'b0; read = 1'b0;
        end
    endtask

    // Driver: theo Muc 16.4 cua sach; giao dich ghi co rstart = 1 de bus o HOLD.
    localparam [31:0] I2C_START_CMD   = 32'h000, I2C_WR_CMD   = 32'h100,
                      I2C_RD_CMD      = 32'h200, I2C_STOP_CMD = 32'h300,
                      I2C_RESTART_CMD = 32'h400;
    reg [31:0] d;

    task i2c_set_freq;
        input integer f;
        bus_wr(5'd0, 100000000 / f / 4);
    endtask

    task i2c_cho_ready;                         // hoi vong bit 8, d giu lan doc cuoi
        integer t;
        begin
            bus_rd(5'd0, d); t = 0;
            while (d[8] !== 1'b1 && t < 400000) begin bus_rd(5'd0, d); t = t + 1; end
            if (t >= 400000) loi("ready khong ve 1");
        end
    endtask

    task i2c_start;   begin i2c_cho_ready; bus_wr(5'd1, I2C_START_CMD);   end endtask
    task i2c_restart; begin i2c_cho_ready; bus_wr(5'd1, I2C_RESTART_CMD); end endtask
    task i2c_stop;    begin i2c_cho_ready; bus_wr(5'd1, I2C_STOP_CMD);    end endtask

    task i2c_write_byte;                        // kq = 0: ACK; -1: NACK
        input  [7:0]  v;
        output integer kq;
        begin
            i2c_cho_ready;
            bus_wr(5'd1, I2C_WR_CMD | v);
            i2c_cho_ready;
            kq = d[9] ? -1 : 0;
        end
    endtask

    task i2c_read_byte;                         // cuoi = 1: tra NACK
        input        cuoi;
        output [7:0] v;
        begin
            i2c_cho_ready;
            bus_wr(5'd1, I2C_RD_CMD | cuoi);
            i2c_cho_ready;
            v = d[7:0];
        end
    endtask

    reg [7:0] wb [0:15];                        // byte can ghi
    reg [7:0] rb [0:15];                        // byte doc duoc
    task i2c_write_transaction;                 // kq: tong cac ket qua ACK
        input  [6:0]   dev;
        input  integer n, rstart;
        output integer kq;
        integer i, k;
        begin
            i2c_start;
            i2c_write_byte({dev, 1'b0}, kq);
            for (i = 0; i < n; i = i + 1) begin
                i2c_write_byte(wb[i], k); kq = kq + k;
            end
            if (rstart == 0) i2c_stop;          // rstart = 1: giu bus o HOLD
            n_gd = n_gd + 1;
        end
    endtask

    task i2c_read_transaction;
        input  [6:0]   dev;
        input  integer n, rstart;
        output integer kq;
        integer i;
        begin
            i2c_start;                          // o HOLD, START sinh Sr
            i2c_write_byte({dev, 1'b1}, kq);
            for (i = 0; i < n; i = i + 1) i2c_read_byte(i == n - 1, rb[i]);
            if (rstart == 0) i2c_stop;
            n_gd = n_gd + 1;
        end
    endtask

    // Doc n thanh ghi ADT7420 tu dia chi a: ghi con tro, Sr, doc.
    integer kq1, kq2;
    task adt_doc;
        input [7:0]   a;
        input integer n;
        begin
            wb[0] = a;
            i2c_write_transaction(7'h4b, 1, 1, kq1);
            i2c_read_transaction(7'h4b, n, 0, kq2);
            if (kq1 != 0 || kq2 != 0) loi("ADT7420 khong ACK");
        end
    endtask

    real nhiet;
    task doi_nhiet;                             // 13 bit cao, bu 2, 1/16 do C
        reg [15:0] w;
        begin
            w = {rb[0], rb[1]};
            if (w[15]) nhiet = ($itor(w >> 3) - 8192.0) / 16.0;
            else       nhiet = $itor(w >> 3) / 16.0;
        end
    endtask

    initial begin
        #(60_000_000.0);
        $display("LOI: qua 60 ms thoi gian mo phong, mach khong tra loi");
        $display("KET QUA: KHONG DAT (qua gioi han thoi gian)");
        $finish;
    end

    integer k, n0;
    initial begin
        $display("Bai 4.2 - i2c_core: driver va mo hinh ADT7420");
        cyc = 0; n_loi = 0; n_doc = 0; n_gd = 0; t_len = 0.0; ck_min = 1.0e12;
        cs = 1'b0; read = 1'b0; write = 1'b0; addr = 5'd0; wr_data = 32'd0;
        mon_en = 1'b0; pha = "sau reset";
        // Bang thanh ghi cua ADT7420: nhiet do, trang thai, cau hinh, nguong, ID.
        adt.r[8'h00] = 8'h0c; adt.r[8'h01] = 8'h80;       // +25,0 do C
        adt.r[8'h04] = 8'h20; adt.r[8'h05] = 8'h00;       // T_HIGH = 64 do C
        adt.r[8'h06] = 8'h05; adt.r[8'h07] = 8'h00;       // T_LOW = 10 do C
        adt.r[8'h08] = 8'h49; adt.r[8'h09] = 8'h80;       // T_CRIT = 147 do C
        adt.r[8'h0a] = 8'h05; adt.r[8'h0b] = 8'hcb;       // T_HYST, ID
        adt.ghi_duoc = 256'd0;
        for (k = 3; k <= 10; k = k + 1) adt.ghi_duoc[k] = 1'b1;
        nrst = 1'b1;
        #1 nrst = 1'b0;
        #20 nrst = 1'b1;
        mon.che_do(0, 1'b1);
        mon_en = 1'b1;
        // 1. Sau reset: ready = 1, bus nghi; doc ID voi dvsr mac dinh.
        bus_rd(5'd0, d);
        if (d[8] !== 1'b1) loi("ready phai bang 1 sau reset");
        if (scl !== 1'b1 || sda !== 1'b1) loi("bus phai nghi sau reset");
        adt_doc(8'h0b, 1);
        if (rb[0] !== 8'hcb) loi("doc ID sai");
        if (ck_min != 4.0 * 251 * 10.0) loi("chu ky scl sau reset phai la 1004 chu ky");
        // 2. 100 kHz: doc ID, in nhat ky giao dich.
        pha = "doc ID";
        i2c_set_freq(100000);
        i2c_cho_ready; mon.nhat_ky = "";       // cho STOP truoc do xong
        adt_doc(8'h0b, 1);
        if (rb[0] !== 8'hcb) loi("doc ID sai");
        i2c_cho_ready;
        $display("  ID = 0x%02h: %0s", rb[0], mon.nhat_ky);
        // 3. Nhiet do duong va am.
        pha = "nhiet do";
        adt_doc(8'h00, 2);
        doi_nhiet;
        if (rb[0] !== 8'h0c || rb[1] !== 8'h80) loi("doc nhiet do sai");
        $display("  nhiet do = 0x%02h%02h -> %0.2f do C", rb[0], rb[1], nhiet);
        adt.r[8'h00] = 8'hfb; adt.r[8'h01] = 8'h00;       // -10,0 do C
        adt_doc(8'h00, 2);
        doi_nhiet;
        if (rb[0] !== 8'hfb || rb[1] !== 8'h00) loi("doc nhiet do sai");
        $display("  nhiet do = 0x%02h%02h -> %0.2f do C", rb[0], rb[1], nhiet);
        // 4. Ghi cau hinh va nguong roi doc lai; ghi vao ID khong co tac dung.
        pha = "ghi roi doc lai";
        wb[0] = 8'h03; wb[1] = 8'h80; wb[2] = 8'h1c; wb[3] = 8'h80;
        i2c_write_transaction(7'h4b, 4, 0, kq1);
        if (kq1 != 0) loi("ADT7420 khong ACK");
        adt_doc(8'h03, 3);
        if (rb[0] !== 8'h80 || rb[1] !== 8'h1c || rb[2] !== 8'h80) loi("doc lai sau khi ghi sai");
        wb[0] = 8'h0b; wb[1] = 8'h00;
        i2c_write_transaction(7'h4b, 2, 0, kq1);
        adt_doc(8'h0b, 1);
        if (rb[0] !== 8'hcb) loi("ghi vao thanh ghi chi doc da lam doi gia tri");
        // 5. Sai dia chi: driver bao NACK, ADT7420 khong tra loi.
        pha = "sai dia chi";
        n0 = adt.n_ack;
        wb[0] = 8'h00;
        i2c_write_transaction(7'h48, 1, 0, kq1);
        if (kq1 == 0) loi("driver phai bao NACK khi sai dia chi");
        if (adt.n_ack != n0) loi("ADT7420 tra loi dia chi cua thiet bi khac");
        // 6. 400 kHz: doc nhiet do; do chu ky scl.
        pha = "400 kHz";
        i2c_set_freq(400000);
        mon.che_do(1, 1'b0);
        ck_min = 1.0e12;
        adt_doc(8'h00, 2);
        if (rb[0] !== 8'hfb || rb[1] !== 8'h00) loi("doc nhiet do sai");
        if (ck_min != 4.0 * 63 * 10.0) loi("chu ky scl khac gia tri da dat");
        // 7. Ghi khi cs = 0 khong co tac dung.
        pha = "cs = 0";
        i2c_set_freq(100000);
        mon.che_do(0, 1'b1);
        n0 = mon.n_s + mon.n_sr;
        @(negedge clk);
        write = 1'b1; addr = 5'd1; wr_data = I2C_START_CMD;
        @(negedge clk);
        write = 1'b1; addr = 5'd0; wr_data = 32'd4;
        @(negedge clk);
        write = 1'b0;
        repeat (2000) @(negedge clk);
        if (mon.n_s + mon.n_sr != n0) loi("ghi khi cs = 0 da bat dau giao dich");
        ck_min = 1.0e12;
        adt_doc(8'h0b, 1);
        if (rb[0] !== 8'hcb) loi("doc ID sai");
        if (ck_min != 4.0 * 251 * 10.0) loi("ghi khi cs = 0 da doi dvsr");
        // Tong ket.
        repeat (100) @(negedge clk);
        n_loi = n_loi + mon.n_loi;
        if (n_loi == 0)
            $display("KET QUA: DAT (%0d giao dich, %0d lan doc, 0 loi)", n_gd, n_doc);
        else
            $display("KET QUA: KHONG DAT (%0d loi)", n_loi);
        $finish;
    end
endmodule
