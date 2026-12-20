// HK-1 — Resonant Fractal Compression harmonic datapath (one step)
// Computes F(c,p,d) = (unicode(c) * 432 / (p+1)) * phi^-d in Q1.15 fixed point.
// Two rounding stages, 16-bit saturated output. This is the ARITHMETIC CORE,
// not the compressor: no claim of a 150:1 ratio comes from this block.
//
// Fused Stage-1 LUT: 432 * recip_q15(p) = 16 * (27 * recip_q15(p)) = 16 * m_pos(p).
// Therefore ((ch * 432) * recip_q15(p) + 16384) >> 15 === ((ch * m_pos(p)) + 1024) >> 11,
// eliminating one multiplier stage and narrowing stage1 to 17 bits [16:0].
`default_nettype none

module rfc_mac (
    input  wire [7:0]  ch,     // unicode byte (0..255)
    input  wire [3:0]  pos,    // p, 0..15 -> fused 27*recip_q15 LUT
    input  wire [3:0]  depth,  // d, 0..15, LUT valid for 0..10
    output reg  [15:0] value
);
    // m_pos(p) = 27 * recip_q15(p), fits in 20 bits (max 27 * 32768 = 884736)
    function [19:0] m_pos_q11;
        input [3:0] p;
        begin
            case (p)
                4'd0:  m_pos_q11 = 20'd884736; // 27 * 32768
                4'd1:  m_pos_q11 = 20'd442368; // 27 * 16384
                4'd2:  m_pos_q11 = 20'd294921; // 27 * 10923
                4'd3:  m_pos_q11 = 20'd221184; // 27 * 8192
                4'd4:  m_pos_q11 = 20'd176958; // 27 * 6554
                4'd5:  m_pos_q11 = 20'd147447; // 27 * 5461
                4'd6:  m_pos_q11 = 20'd126387; // 27 * 4681
                4'd7:  m_pos_q11 = 20'd110592; // 27 * 4096
                4'd8:  m_pos_q11 = 20'd98307;  // 27 * 3641
                4'd9:  m_pos_q11 = 20'd88479;  // 27 * 3277
                4'd10: m_pos_q11 = 20'd80433;  // 27 * 2979
                4'd11: m_pos_q11 = 20'd73737;  // 27 * 2731
                4'd12: m_pos_q11 = 20'd68067;  // 27 * 2521
                4'd13: m_pos_q11 = 20'd63207;  // 27 * 2341
                4'd14: m_pos_q11 = 20'd58995;  // 27 * 2185
                default: m_pos_q11 = 20'd55296; // 27 * 2048
            endcase
        end
    endfunction

    function [15:0] phi_q15;
        input [3:0] d;
        begin
            case (d)
                4'd0:  phi_q15 = 16'd32768;
                4'd1:  phi_q15 = 16'd20252;
                4'd2:  phi_q15 = 16'd12516;
                4'd3:  phi_q15 = 16'd7735;
                4'd4:  phi_q15 = 16'd4781;
                4'd5:  phi_q15 = 16'd2955;
                4'd6:  phi_q15 = 16'd1826;
                4'd7:  phi_q15 = 16'd1129;
                4'd8:  phi_q15 = 16'd698;
                4'd9:  phi_q15 = 16'd431;
                4'd10: phi_q15 = 16'd266;
                default: phi_q15 = 16'd164; // phi^-11..: clamped, documented
            endcase
        end
    endfunction

    reg [27:0] prod1;
    reg [16:0] stage1;
    reg [31:0] prod2;
    reg [16:0] stage2;

    always @* begin
        // (c * 432 / (p+1)) in Q1.15, rounded (max 110160, 17 bits)
        prod1  = ch * m_pos_q11(pos) + 28'd1024;
        stage1 = prod1[27:11];
        // apply phi^-d, rounded (max 110160, 17 bits)
        prod2  = stage1 * phi_q15(depth) + 32'd16384;
        stage2 = prod2[31:15];
        if (stage2[16])
            value = 16'd65535;
        else
            value = stage2[15:0];
    end
endmodule

`default_nettype wire
