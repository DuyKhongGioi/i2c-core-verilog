`timescale 1ns/1ps
// Monitor va slave BFM cho bus I2C, dung chung cho Bai 4.1 - 4.3 va Chuong 5.

//======================================================================= monitor
// Nhan dien S, Sr, P; bat loi sda va scl doi cung luc, START/STOP giua byte,
// xung dot (x); do bay khoang thoi gian cua UM10204 (don vi ns); ghi nhat ky
// dang "S 96 A 03 A Sr 97 A 0c A 80 N P".
module i2c_monitor (
    input wire en,                              // 0: chi theo doi, khong kiem
    input wire scl,
    input wire sda
);
    localparam K_LOW = 0, K_HIGH = 1, K_HD_STA = 2, K_SU_STA = 3,
               K_SU_STO = 4, K_BUF = 5, K_SU_DAT = 6;
    real    lim [0:6];                          // gioi han dang dung
    real    mn  [0:6];                          // gia tri nho nhat do duoc
    reg     nghiem;                             // 1: vi pham la loi; 0: chi dem
    integer n_loi, n_vp, n_s, n_sr, n_p, n_byte, n_nack;
    reg [8*400-1:0] nhat_ky;

    reg     scl_t, sda_t, ban;
    real    t_len, t_xuong, t_sda, t_s, t_p;
    integer nbit;                               // so suon len scl trong khung 9 bit
    reg [8:0] sr;

    function [8*8-1:0] ten;
        input integer i;
        case (i)
            K_LOW:    ten = "t_LOW";
            K_HIGH:   ten = "t_HIGH";
            K_HD_STA: ten = "t_HD;STA";
            K_SU_STA: ten = "t_SU;STA";
            K_SU_STO: ten = "t_SU;STO";
            K_BUF:    ten = "t_BUF";
            default:  ten = "t_SU;DAT";
        endcase
    endfunction

    task xoa_min;                               // bat dau mot dot do moi
        integer i;
        begin
            for (i = 0; i < 7; i = i + 1) mn[i] = 1.0e12;
            n_vp = 0;
        end
    endtask

    task che_do;                                // m = 0: chuan; m = 1: nhanh
        input integer m;
        input         ng;
        begin
            if (m == 0) begin
                lim[K_LOW]    = 4700.0; lim[K_HIGH]   = 4000.0;
                lim[K_HD_STA] = 4000.0; lim[K_SU_STA] = 4700.0;
                lim[K_SU_STO] = 4000.0; lim[K_BUF]    = 4700.0;
                lim[K_SU_DAT] = 250.0;
            end else begin
                lim[K_LOW]    = 1300.0; lim[K_HIGH]   = 600.0;
                lim[K_HD_STA] = 600.0;  lim[K_SU_STA] = 600.0;
                lim[K_SU_STO] = 600.0;  lim[K_BUF]    = 1300.0;
                lim[K_SU_DAT] = 100.0;
            end
            nghiem = ng;
            t_p    = -1.0;                      // khong do t_BUF qua hai dot
            xoa_min;
        end
    endtask

    task bao;
        input [8*40-1:0] s;
        begin
            if (n_loi < 12) $display("LOI monitor, t = %0.3f us: %0s", $realtime / 1000.0, s);
            n_loi = n_loi + 1;
        end
    endtask

    task kiem;                                  // khoang do d phai >= lim[i]
        input integer i;
        input real    d;
        begin
            if (d < mn[i]) mn[i] = d;
            if (d < lim[i] - 0.001) begin
                if (nghiem) begin
                    if (n_loi < 12)
                        $display("LOI monitor, t = %0.3f us: %0s = %0.3f us < %0.3f us",
                                 $realtime / 1000.0, ten(i), d / 1000.0, lim[i] / 1000.0);
                    n_loi = n_loi + 1;
                end else
                    n_vp = n_vp + 1;
            end
        end
    endtask

    task in_min;                                // in gia tri nho nhat cua dot do
        integer i;
        begin
            for (i = 0; i < 7; i = i + 1)
                if (mn[i] < 1.0e11)
                    $display("  %-9s nho nhat %6.3f us, toi thieu %5.3f us%0s", ten(i),
                             mn[i] / 1000.0, lim[i] / 1000.0,
                             (mn[i] < lim[i] - 0.001) ? "  <-- vi pham" : "");
        end
    endtask

    task buoc;                                  // xu ly mot lan scl hoac sda doi
        reg  dc, dd;
        real t;
        begin
            t  = $realtime;
            dc = (scl !== scl_t);
            dd = (sda !== sda_t);
            if (scl === 1'bx || sda === 1'bx)
                bao("xung dot tren bus (gia tri x)");
            else if (dc && dd) begin
                bao("sda va scl doi cung luc");
                if (scl === 1'b1) begin
                    if (nbit == 9) nbit = 0;
                    nbit = nbit + 1; t_len = t;
                end else
                    t_xuong = t;
                t_sda = t;
            end else if (dd && scl === 1'b1) begin          // S, Sr hoac P
                if (nbit > 1) bao("START/STOP giua byte");  // truoc S/P chi co 1 suon len
                if (sda === 1'b0) begin
                    if (ban) begin
                        n_sr = n_sr + 1;
                        kiem(K_SU_STA, t - t_len);
                        $sformat(nhat_ky, "%0s Sr", nhat_ky);
                    end else begin
                        n_s = n_s + 1;
                        if (t_p >= 0.0) kiem(K_BUF, t - t_p);
                        if (nhat_ky == "") nhat_ky = "S";
                        else $sformat(nhat_ky, "%0s S", nhat_ky);
                    end
                    ban = 1'b1; t_s = t;
                end else begin
                    if (ban) kiem(K_SU_STO, t - t_len);
                    n_p = n_p + 1; ban = 1'b0; t_p = t;
                    $sformat(nhat_ky, "%0s P", nhat_ky);
                end
                nbit = 0;
            end else if (dd)
                t_sda = t;                                  // doi du lieu khi scl thap
            else if (dc && scl === 1'b1) begin              // scl len
                if (ban) begin
                    kiem(K_LOW, t - t_xuong);
                    if (t_sda > t_xuong) kiem(K_SU_DAT, t - t_sda);
                    if (nbit == 9) nbit = 0;
                    nbit = nbit + 1;
                    sr   = {sr[7:0], sda};
                    if (nbit == 9) begin
                        n_byte = n_byte + 1;
                        if (sr[0]) n_nack = n_nack + 1;
                        $sformat(nhat_ky, "%0s %02h %0s", nhat_ky, sr[8:1], sr[0] ? "N" : "A");
                    end
                end
                t_len = t;
            end else if (dc) begin                          // scl xuong
                if (ban) begin
                    if (t_s > t_len) kiem(K_HD_STA, t - t_s);   // suon xuong dau sau S/Sr
                    else             kiem(K_HIGH, t - t_len);
                end
                t_xuong = t;
            end
        end
    endtask

    initial begin
        scl_t = 1'b1; sda_t = 1'b1; ban = 1'b0; nbit = 0; sr = 9'd0;
        t_len = 0.0; t_xuong = 0.0; t_sda = 0.0; t_s = -1.0; t_p = -1.0;
        n_loi = 0; n_s = 0; n_sr = 0; n_p = 0; n_byte = 0; n_nack = 0;
        nhat_ky = "";
        che_do(0, 1'b1);
    end

    // Cho moi thay doi cung thoi diem lang xuong roi moi xet.
    always @(scl or sda) begin
        #0.01;
        if (en) buoc;
        scl_t = scl;
        sda_t = sda;
    end
endmodule

//===================================================================== slave BFM
// Slave dia chi ADDR co 256 thanh ghi 8 bit va mot con tro. Ghi: byte du lieu
// dau tien la con tro, cac byte sau ghi vao r[ptr] roi tang con tro. Doc: gui
// r[ptr] roi tang con tro, dung khi master tra NACK. Slave dat sda t_tre ns sau
// suon xuong scl. Clock stretching: keo_mau = 1 giu scl thap t_keo ns sau bit
// ACK, keo_mau = 2 sau moi bit; khi keo, sda doi 300 ns truoc khi tha scl.
module i2c_slave_bfm #(
    parameter [6:0] ADDR = 7'h4b
) (
    inout wire scl,
    inout wire sda
);
    reg  [7:0]   r [0:255];
    reg  [255:0] ghi_duoc;                      // bit i = 1: r[i] ghi duoc
    reg  [7:0]   ptr;
    real         t_tre, t_keo;
    integer      keo_mau;
    integer      n_gd, n_ack, n_nack_dc, n_ghi, n_doc, n_keo;

    reg     sda_o, scl_o;                       // 0: keo xuong; 1: tha
    assign sda = sda_o ? 1'bz : 1'b0;
    assign scl = scl_o ? 1'bz : 1'b0;

    localparam DCHI = 0, NHAN = 1, GUI = 2, BO = 3;
    integer pha, nbit, i;
    reg     ban, rw, dau, ack_m, keo;
    reg [7:0] sr;

    initial begin
        sda_o = 1'b1; scl_o = 1'b1; ban = 1'b0; pha = BO; nbit = 0;
        ptr = 8'd0; t_tre = 300.0; t_keo = 0.0; keo_mau = 0;
        ghi_duoc = {256{1'b1}};
        n_gd = 0; n_ack = 0; n_nack_dc = 0; n_ghi = 0; n_doc = 0; n_keo = 0;
        for (i = 0; i < 256; i = i + 1) r[i] = 8'h00;
    end

    // START hoac Sr: sda xuong khi scl cao.
    always @(negedge sda) begin
        #0.01;
        if (scl === 1'b1 && sda === 1'b0) begin
            ban = 1'b1; pha = DCHI; nbit = 0; sda_o = 1'b1; n_gd = n_gd + 1;
        end
    end
    // STOP: sda len khi scl cao.
    always @(posedge sda) begin
        #0.01;
        if (scl === 1'b1 && sda === 1'b1) begin
            ban = 1'b0; pha = BO; nbit = 0; sda_o = 1'b1;
        end
    end

    // Suon len scl: lay mau bit du lieu hoac bit ACK cua master.
    always @(posedge scl) begin
        #0.01;
        if (ban && pha != BO) begin
            nbit = nbit + 1;
            if (nbit <= 8) begin
                if (pha == DCHI || pha == NHAN) sr = {sr[6:0], sda};
            end else if (pha == GUI)
                ack_m = sda;
        end
    end

    task dat_sda;                               // viec cua slave sau suon xuong scl
        begin
            case (nbit)
                8: case (pha)                   // xong 8 bit: chuan bi bit ACK
                       DCHI:
                           if (sr[7:1] == ADDR) begin
                               rw = sr[0]; sda_o = 1'b0; n_ack = n_ack + 1;
                           end else begin
                               pha = BO; n_nack_dc = n_nack_dc + 1;
                           end
                       NHAN: begin
                           if (dau) ptr = sr;
                           else begin
                               if (ghi_duoc[ptr]) r[ptr] = sr;
                               ptr = ptr + 8'd1; n_ghi = n_ghi + 1;
                           end
                           dau = 1'b0; sda_o = 1'b0;
                       end
                       default: sda_o = 1'b1;   // GUI: tha sda cho master tra ACK
                   endcase
                9: begin                        // xong bit ACK
                       nbit = 0;
                       case (pha)
                           DCHI:
                               if (rw) begin
                                   pha = GUI; sr = r[ptr]; ptr = ptr + 8'd1;
                                   n_doc = n_doc + 1; sda_o = sr[7];
                               end else begin
                                   pha = NHAN; dau = 1'b1; sda_o = 1'b1;
                               end
                           NHAN: sda_o = 1'b1;
                           default:
                               if (ack_m == 1'b0) begin
                                   sr = r[ptr]; ptr = ptr + 8'd1;
                                   n_doc = n_doc + 1; sda_o = sr[7];
                               end else begin
                                   pha = BO; sda_o = 1'b1;
                               end
                       endcase
                   end
                default: if (pha == GUI) sda_o = sr[7 - nbit];
            endcase
        end
    endtask

    // Suon xuong scl: (keo dai scl), dat bit ke tiep len sda.
    always @(negedge scl) begin
        #0.01;
        if (ban && pha != BO) begin
            keo = (keo_mau == 2) || (keo_mau == 1 && nbit == 9);
            if (keo && t_keo >= 600.0) begin
                scl_o = 1'b0; n_keo = n_keo + 1;
                #(t_keo - 300.0);
                dat_sda;
                #(300.0);
                scl_o = 1'b1;
            end else begin
                #(t_tre);
                dat_sda;
            end
        end
    end
endmodule
