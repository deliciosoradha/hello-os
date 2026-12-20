/* tb_rfc_dump.v — generates `golden_rfc.txt`: the RTL's own outputs for the
 * RFC MAC vector space exercised by `tb_hk1.v` (8 chars x 16 pos x 11 depth),
 * one line per vector: `ch pos depth value`.
 */
`timescale 1ns/1ps
`default_nettype none

module tb_rfc_dump;
    integer    ch_i;
    integer    p;
    integer    d;
    reg [7:0]  ch;
    wire [15:0] value;

    rfc_mac_iw dut (
        .ch    (ch),
        .pos   (p[3:0]),
        .depth (d[3:0]),
        .value (value)
    );

    integer fd;
    integer i;
    integer chars [0:7];

    initial begin
        chars[0]=0; chars[1]=1; chars[2]=2; chars[3]=65;
        chars[4]=127; chars[5]=128; chars[6]=200; chars[7]=255;

        fd = $fopen("golden_rfc.txt", "w");
        if (fd == 0) begin
            $display("FAIL: cannot open golden_rfc.txt");
            $finish;
        end
        for (i = 0; i < 8; i = i + 1) begin
            ch = chars[i][7:0];
            for (p = 0; p < 16; p = p + 1) begin
                for (d = 0; d <= 10; d = d + 1) begin
                    #1;
                    $fdisplay(fd, "%0d %0d %0d %0d", ch, p, d, value);
                end
            end
        end
        $fclose(fd);
        $display("rfc dump: 1408 vectors written");
        $finish;
    end
endmodule

`default_nettype wire
