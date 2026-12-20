// HK-1 — Proof-of-Karma nonce gate
// Real gate: nNonce % 108 == 0 (see pow.cpp). Factored via CRT (108 = 4 * 27)
// into nonce[1:0] == 2'b00 and a parallel 6-bit mod-27 LUT + CSA reduction tree
// over nonce[31:2] (avoiding synthesis of a 32-bit divider tree).
`default_nettype none

module mod108 (
    input  wire [31:0] nonce,
    output wire        pass
);
    function [4:0] mod27_w1;
        input [5:0] x;
        begin
            case (x)
                6'd 0: mod27_w1=5'd 0; 6'd 1: mod27_w1=5'd 1; 6'd 2: mod27_w1=5'd 2; 6'd 3: mod27_w1=5'd 3;
                6'd 4: mod27_w1=5'd 4; 6'd 5: mod27_w1=5'd 5; 6'd 6: mod27_w1=5'd 6; 6'd 7: mod27_w1=5'd 7;
                6'd 8: mod27_w1=5'd 8; 6'd 9: mod27_w1=5'd 9; 6'd10: mod27_w1=5'd10; 6'd11: mod27_w1=5'd11;
                6'd12: mod27_w1=5'd12; 6'd13: mod27_w1=5'd13; 6'd14: mod27_w1=5'd14; 6'd15: mod27_w1=5'd15;
                6'd16: mod27_w1=5'd16; 6'd17: mod27_w1=5'd17; 6'd18: mod27_w1=5'd18; 6'd19: mod27_w1=5'd19;
                6'd20: mod27_w1=5'd20; 6'd21: mod27_w1=5'd21; 6'd22: mod27_w1=5'd22; 6'd23: mod27_w1=5'd23;
                6'd24: mod27_w1=5'd24; 6'd25: mod27_w1=5'd25; 6'd26: mod27_w1=5'd26; 6'd27: mod27_w1=5'd 0;
                6'd28: mod27_w1=5'd 1; 6'd29: mod27_w1=5'd 2; 6'd30: mod27_w1=5'd 3; 6'd31: mod27_w1=5'd 4;
                6'd32: mod27_w1=5'd 5; 6'd33: mod27_w1=5'd 6; 6'd34: mod27_w1=5'd 7; 6'd35: mod27_w1=5'd 8;
                6'd36: mod27_w1=5'd 9; 6'd37: mod27_w1=5'd10; 6'd38: mod27_w1=5'd11; 6'd39: mod27_w1=5'd12;
                6'd40: mod27_w1=5'd13; 6'd41: mod27_w1=5'd14; 6'd42: mod27_w1=5'd15; 6'd43: mod27_w1=5'd16;
                6'd44: mod27_w1=5'd17; 6'd45: mod27_w1=5'd18; 6'd46: mod27_w1=5'd19; 6'd47: mod27_w1=5'd20;
                6'd48: mod27_w1=5'd21; 6'd49: mod27_w1=5'd22; 6'd50: mod27_w1=5'd23; 6'd51: mod27_w1=5'd24;
                6'd52: mod27_w1=5'd25; 6'd53: mod27_w1=5'd26; 6'd54: mod27_w1=5'd 0; 6'd55: mod27_w1=5'd 1;
                6'd56: mod27_w1=5'd 2; 6'd57: mod27_w1=5'd 3; 6'd58: mod27_w1=5'd 4; 6'd59: mod27_w1=5'd 5;
                6'd60: mod27_w1=5'd 6; 6'd61: mod27_w1=5'd 7; 6'd62: mod27_w1=5'd 8; 6'd63: mod27_w1=5'd 9;
                default: mod27_w1=5'd0;
            endcase
        end
    endfunction

    function [4:0] mod27_w10;
        input [5:0] x;
        begin
            case (x)
                6'd 0: mod27_w10=5'd 0; 6'd 1: mod27_w10=5'd10; 6'd 2: mod27_w10=5'd20; 6'd 3: mod27_w10=5'd 3;
                6'd 4: mod27_w10=5'd13; 6'd 5: mod27_w10=5'd23; 6'd 6: mod27_w10=5'd 6; 6'd 7: mod27_w10=5'd16;
                6'd 8: mod27_w10=5'd26; 6'd 9: mod27_w10=5'd 9; 6'd10: mod27_w10=5'd19; 6'd11: mod27_w10=5'd 2;
                6'd12: mod27_w10=5'd12; 6'd13: mod27_w10=5'd22; 6'd14: mod27_w10=5'd 5; 6'd15: mod27_w10=5'd15;
                6'd16: mod27_w10=5'd25; 6'd17: mod27_w10=5'd 8; 6'd18: mod27_w10=5'd18; 6'd19: mod27_w10=5'd 1;
                6'd20: mod27_w10=5'd11; 6'd21: mod27_w10=5'd21; 6'd22: mod27_w10=5'd 4; 6'd23: mod27_w10=5'd14;
                6'd24: mod27_w10=5'd24; 6'd25: mod27_w10=5'd 7; 6'd26: mod27_w10=5'd17; 6'd27: mod27_w10=5'd 0;
                6'd28: mod27_w10=5'd10; 6'd29: mod27_w10=5'd20; 6'd30: mod27_w10=5'd 3; 6'd31: mod27_w10=5'd13;
                6'd32: mod27_w10=5'd23; 6'd33: mod27_w10=5'd 6; 6'd34: mod27_w10=5'd16; 6'd35: mod27_w10=5'd26;
                6'd36: mod27_w10=5'd 9; 6'd37: mod27_w10=5'd19; 6'd38: mod27_w10=5'd 2; 6'd39: mod27_w10=5'd12;
                6'd40: mod27_w10=5'd22; 6'd41: mod27_w10=5'd 5; 6'd42: mod27_w10=5'd15; 6'd43: mod27_w10=5'd25;
                6'd44: mod27_w10=5'd 8; 6'd45: mod27_w10=5'd18; 6'd46: mod27_w10=5'd 1; 6'd47: mod27_w10=5'd11;
                6'd48: mod27_w10=5'd21; 6'd49: mod27_w10=5'd 4; 6'd50: mod27_w10=5'd14; 6'd51: mod27_w10=5'd24;
                6'd52: mod27_w10=5'd 7; 6'd53: mod27_w10=5'd17; 6'd54: mod27_w10=5'd 0; 6'd55: mod27_w10=5'd10;
                6'd56: mod27_w10=5'd20; 6'd57: mod27_w10=5'd 3; 6'd58: mod27_w10=5'd13; 6'd59: mod27_w10=5'd23;
                6'd60: mod27_w10=5'd 6; 6'd61: mod27_w10=5'd16; 6'd62: mod27_w10=5'd26; 6'd63: mod27_w10=5'd 9;
                default: mod27_w10=5'd0;
            endcase
        end
    endfunction

    function [4:0] mod27_w19;
        input [5:0] x;
        begin
            case (x)
                6'd 0: mod27_w19=5'd 0; 6'd 1: mod27_w19=5'd19; 6'd 2: mod27_w19=5'd11; 6'd 3: mod27_w19=5'd 3;
                6'd 4: mod27_w19=5'd22; 6'd 5: mod27_w19=5'd14; 6'd 6: mod27_w19=5'd 6; 6'd 7: mod27_w19=5'd25;
                6'd 8: mod27_w19=5'd17; 6'd 9: mod27_w19=5'd 9; 6'd10: mod27_w19=5'd 1; 6'd11: mod27_w19=5'd20;
                6'd12: mod27_w19=5'd12; 6'd13: mod27_w19=5'd 4; 6'd14: mod27_w19=5'd23; 6'd15: mod27_w19=5'd15;
                6'd16: mod27_w19=5'd 7; 6'd17: mod27_w19=5'd26; 6'd18: mod27_w19=5'd18; 6'd19: mod27_w19=5'd10;
                6'd20: mod27_w19=5'd 2; 6'd21: mod27_w19=5'd21; 6'd22: mod27_w19=5'd13; 6'd23: mod27_w19=5'd 5;
                6'd24: mod27_w19=5'd24; 6'd25: mod27_w19=5'd16; 6'd26: mod27_w19=5'd 8; 6'd27: mod27_w19=5'd 0;
                6'd28: mod27_w19=5'd19; 6'd29: mod27_w19=5'd11; 6'd30: mod27_w19=5'd 3; 6'd31: mod27_w19=5'd22;
                6'd32: mod27_w19=5'd14; 6'd33: mod27_w19=5'd 6; 6'd34: mod27_w19=5'd25; 6'd35: mod27_w19=5'd17;
                6'd36: mod27_w19=5'd 9; 6'd37: mod27_w19=5'd 1; 6'd38: mod27_w19=5'd20; 6'd39: mod27_w19=5'd12;
                6'd40: mod27_w19=5'd 4; 6'd41: mod27_w19=5'd23; 6'd42: mod27_w19=5'd15; 6'd43: mod27_w19=5'd 7;
                6'd44: mod27_w19=5'd26; 6'd45: mod27_w19=5'd18; 6'd46: mod27_w19=5'd10; 6'd47: mod27_w19=5'd 2;
                6'd48: mod27_w19=5'd21; 6'd49: mod27_w19=5'd13; 6'd50: mod27_w19=5'd 5; 6'd51: mod27_w19=5'd24;
                6'd52: mod27_w19=5'd16; 6'd53: mod27_w19=5'd 8; 6'd54: mod27_w19=5'd 0; 6'd55: mod27_w19=5'd19;
                6'd56: mod27_w19=5'd11; 6'd57: mod27_w19=5'd 3; 6'd58: mod27_w19=5'd22; 6'd59: mod27_w19=5'd14;
                6'd60: mod27_w19=5'd 6; 6'd61: mod27_w19=5'd25; 6'd62: mod27_w19=5'd17; 6'd63: mod27_w19=5'd 9;
                default: mod27_w19=5'd0;
            endcase
        end
    endfunction

    wire [4:0] r0 = mod27_w1 (nonce[7:2]);
    wire [4:0] r1 = mod27_w10(nonce[13:8]);
    wire [4:0] r2 = mod27_w19(nonce[19:14]);
    wire [4:0] r3 = mod27_w1 (nonce[25:20]);
    wire [4:0] r4 = mod27_w10(nonce[31:26]);

    // 3:2 CSA reduction tree for five 5-bit remainders (max sum = 130)
    wire [5:0] s1 = {1'b0, (r0 ^ r1 ^ r2)};
    wire [5:0] c1 = {((r0 & r1) | (r1 & r2) | (r0 & r2)), 1'b0};

    wire [5:0] s2 = s1 ^ c1 ^ {1'b0, r3};
    wire [6:0] c2 = {((s1 & c1) | (c1 & {1'b0, r3}) | (s1 & {1'b0, r3})), 1'b0};

    wire [6:0] s3 = {1'b0, s2} ^ c2 ^ {2'b0, r4};
    wire [7:0] c3 = {((({1'b0, s2} & c2) | (c2 & {2'b0, r4}) | ({1'b0, s2} & {2'b0, r4}))), 1'b0};

    wire [7:0] sum = {1'b0, s3} + c3;
    wire       div27 = !sum[7] && (
        (sum[6:0] == 7'd0)  ||
        (sum[6:0] == 7'd27) ||
        (sum[6:0] == 7'd54) ||
        (sum[6:0] == 7'd81) ||
        (sum[6:0] == 7'd108)
    );

    assign pass = (nonce[1:0] == 2'b00) && div27;
endmodule

`default_nettype wire
