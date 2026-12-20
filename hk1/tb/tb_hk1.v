// HK-1 self-checking testbench (Icarus Verilog, Verilog-2001)
// - MOD-108: 5.000 random 32-bit nonces + edge cases vs behavioural %
// - RFC MAC:  1.408 (char,pos,depth) vectors vs integer reference model
// - Hilbert order 4: bijection over all 256 cells + anchor
// - Hilbert order 8: dumps 65.536 points for external permutation/adjacency check
`timescale 1ns/1ps
`default_nettype none

module tb_hk1;
    reg clk = 0;
    reg rst_n = 0;
    reg [7:0] ui_in = 0;
    reg [7:0] uio_in = 0;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;

    integer errors = 0;
    integer checks = 0;

    always #10 clk = ~clk; // 50 MHz

    hk1_top dut (
        .ui_in  (ui_in),
        .uo_out (uo_out),
        .uio_in (uio_in),
        .uio_out(uio_out),
        .uio_oe (uio_oe),
        .clk    (clk),
        .rst_n  (rst_n)
    );

    // ---------- helpers ----------
    task load_nonce(input [31:0] n);
        integer i;
        reg [7:0] b;
        begin
            for (i = 0; i < 4; i = i + 1) begin
                case (i)
                    0: b = n[7:0];
                    1: b = n[15:8];
                    2: b = n[23:16];
                    default: b = n[31:24];
                endcase
                uio_in = {3'b000, i[1:0], 3'b001}; // arg=index, cmd=1
                ui_in  = b;
                #1; @(posedge clk); #1;
            end
            #1;
        end
    endtask

    task set_depth(input [3:0] d);
        begin
            uio_in = {d, 3'd6};
            #1; @(posedge clk); #1;
        end
    endtask

    function integer recip_ref(input integer p);
        begin
            case (p)
                0: recip_ref = 32768; 1: recip_ref = 16384; 2: recip_ref = 10923;
                3: recip_ref = 8192;  4: recip_ref = 6554;  5: recip_ref = 5461;
                6: recip_ref = 4681;  7: recip_ref = 4096;  8: recip_ref = 3641;
                9: recip_ref = 3277; 10: recip_ref = 2979; 11: recip_ref = 2731;
                12: recip_ref = 2521; 13: recip_ref = 2341; 14: recip_ref = 2185;
                default: recip_ref = 2048;
            endcase
        end
    endfunction

    function integer phi_ref(input integer d);
        begin
            case (d)
                0: phi_ref = 32768; 1: phi_ref = 20252; 2: phi_ref = 12516;
                3: phi_ref = 7735;  4: phi_ref = 4781;  5: phi_ref = 2955;
                6: phi_ref = 1826;  7: phi_ref = 1129;  8: phi_ref = 698;
                9: phi_ref = 431;  10: phi_ref = 266;
                default: phi_ref = 164;
            endcase
        end
    endfunction

    // ---------- Hilbert models ----------
    reg  [7:0]  hx, hy;
    wire [15:0] h8;
    hilbert2d #(.ORDER(8)) h8_dut (.x_in(hx), .y_in(hy), .d_out(h8));

    wire [7:0] h4;
    hilbert2d #(.ORDER(4)) h4_dut (
        .x_in (uio_in[6:3]),
        .y_in (ui_in[3:0]),
        .d_out(h4)
    );

    integer fd;
    integer x, y, i, n;
    reg [31:0] nu;
    reg [7:0]  xb, yb;
    reg [15:0] seen4 [0:255];
    reg [15:0] idx4;
    reg [15:0] expv;

    initial begin
        if ($test$plusargs("dump"))
            fd = $fopen("vectors/hilbert8.txt", "w");
        else
            fd = 0;

        repeat (3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);
        #1;

        // ---------------- MOD-108 ----------------
        load_nonce(32'd0);
        uio_in = 3'd2; #2;
        checks = checks + 1;
        if (uo_out[0] !== 1'b1) begin
            errors = errors + 1;
            $display("FAIL mod108 nonce=0");
        end

        for (i = 0; i < 5000; i = i + 1) begin
            nu = $random;
            load_nonce(nu);
            uio_in = 3'd2; #2;
            checks = checks + 1;
            if (uo_out[0] !== ((nu % 32'd108) == 32'd0)) begin
                errors = errors + 1;
                if (errors < 10)
                    $display("FAIL mod108 nonce=%0d got=%b", nu, uo_out[0]);
            end
        end
        nu = 32'hFFFFFFFF; load_nonce(nu); uio_in = 3'd2; #2;
        checks = checks + 1;
        if (uo_out[0] !== ((nu % 32'd108) == 32'd0)) begin
            errors = errors + 1; $display("FAIL mod108 edge FFFFFFFF");
        end
        $display("mod108: %0d checks, %0d errors", checks, errors);

        // ---------------- RFC MAC ----------------
        begin : rfc_test
            integer ch, p, d, s1, s2;
            integer chars [0:7];
            chars[0]=0; chars[1]=1; chars[2]=2; chars[3]=65;
            chars[4]=127; chars[5]=128; chars[6]=200; chars[7]=255;
            for (ch = 0; ch < 8; ch = ch + 1) begin
                for (p = 0; p < 16; p = p + 1) begin
                    for (d = 0; d <= 10; d = d + 1) begin
                        set_depth(d[3:0]);
                        uio_in = {3'b000, p[3:0], 3'b011}; // arg=pos, cmd=3
                        ui_in  = chars[ch];
                        #2;
                        s1 = ((chars[ch] * 432) * recip_ref(p) + 16384) >> 15;
                        s2 = (s1 * phi_ref(d) + 16384) >> 15;
                        if (s2 > 65535) s2 = 65535;
                        expv = s2[15:0];
                        checks = checks + 1;
                        if ({uio_out, uo_out} !== expv) begin
                            errors = errors + 1;
                            if (errors < 20)
                                $display("FAIL rfc ch=%0d p=%0d d=%0d got=%0d exp=%0d",
                                         chars[ch], p, d, {uio_out, uo_out}, expv);
                        end
                    end
                end
            end
        end
        $display("rfc: cumulative %0d checks, %0d errors", checks, errors);

        // ---------------- Hilbert order 4: bijection ----------------
        for (i = 0; i < 256; i = i + 1) seen4[i] = 16'hFFFF;
        for (x = 0; x < 16; x = x + 1) begin
            for (y = 0; y < 16; y = y + 1) begin
                xb = x[7:0];
                yb = y[7:0];
                uio_in = {xb[3:0], 3'b100}; // arg=x, cmd=4
                ui_in  = {4'b0000, yb[3:0]};
                #2;
                idx4 = h4;
                checks = checks + 1;
                if ({uio_out, uo_out} !== idx4) begin
                    errors = errors + 1;
                    $display("FAIL hilbert4 wiring x=%0d y=%0d", x, y);
                end
                if (idx4 > 16'd255) begin
                    errors = errors + 1;
                    $display("FAIL hilbert4 range x=%0d y=%0d idx=%0d", x, y, idx4);
                end else if (seen4[idx4] !== 16'hFFFF) begin
                    errors = errors + 1;
                    $display("FAIL hilbert4 duplicate idx=%0d x=%0d y=%0d", idx4, x, y);
                end else begin
                    seen4[idx4] = 16'h0001;
                end
            end
        end
        uio_in = {4'd0, 3'b100}; ui_in = 8'd0; #2;
        checks = checks + 1;
        if ({uio_out, uo_out} !== 16'd0) begin
            errors = errors + 1; $display("FAIL hilbert4 anchor (0,0)");
        end
        $display("hilbert4: cumulative %0d checks, %0d errors", checks, errors);

        // ---------------- Hilbert order 8 dump ----------------
        if (fd != 0) begin
            for (x = 0; x < 256; x = x + 1) begin
                for (y = 0; y < 256; y = y + 1) begin
                    hx = x[7:0];
                    hy = y[7:0];
                    #1;
                    $fdisplay(fd, "%0d %0d %0d", h8, x, y);
                end
            end
            $fclose(fd);
            $display("hilbert8: 65536 puntos volcados");
        end

        if (errors == 0)
            $display("RESULT: PASS (%0d checks)", checks);
        else
            $display("RESULT: FAIL (%0d errors / %0d checks)", errors, checks);
        $finish;
    end
endmodule

`default_nettype wire
