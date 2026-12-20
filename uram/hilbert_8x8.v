// hilbert_8x8.v — Curva Hilbert-2D orden 3 (8x8 = 64 slots por vértice Q4)
// Biyección exacta 0..63; garantiza (0,0) -> 0 (slot raíz invariante).
module hilbert_8x8 (
    input  wire [2:0] x,
    input  wire [2:0] y,
    output reg  [5:0] h_idx
);
    always @(*) begin
        case ({y, x})
            6'd 0: h_idx = 6'd 0;
            6'd 1: h_idx = 6'd 3;
            6'd 2: h_idx = 6'd 4;
            6'd 3: h_idx = 6'd 5;
            6'd 4: h_idx = 6'd58;
            6'd 5: h_idx = 6'd59;
            6'd 6: h_idx = 6'd60;
            6'd 7: h_idx = 6'd63;
            6'd 8: h_idx = 6'd 1;
            6'd 9: h_idx = 6'd 2;
            6'd10: h_idx = 6'd 7;
            6'd11: h_idx = 6'd 6;
            6'd12: h_idx = 6'd57;
            6'd13: h_idx = 6'd56;
            6'd14: h_idx = 6'd61;
            6'd15: h_idx = 6'd62;
            6'd16: h_idx = 6'd14;
            6'd17: h_idx = 6'd13;
            6'd18: h_idx = 6'd 8;
            6'd19: h_idx = 6'd 9;
            6'd20: h_idx = 6'd54;
            6'd21: h_idx = 6'd55;
            6'd22: h_idx = 6'd50;
            6'd23: h_idx = 6'd49;
            6'd24: h_idx = 6'd15;
            6'd25: h_idx = 6'd12;
            6'd26: h_idx = 6'd11;
            6'd27: h_idx = 6'd10;
            6'd28: h_idx = 6'd53;
            6'd29: h_idx = 6'd52;
            6'd30: h_idx = 6'd51;
            6'd31: h_idx = 6'd48;
            6'd32: h_idx = 6'd16;
            6'd33: h_idx = 6'd17;
            6'd34: h_idx = 6'd30;
            6'd35: h_idx = 6'd31;
            6'd36: h_idx = 6'd32;
            6'd37: h_idx = 6'd33;
            6'd38: h_idx = 6'd46;
            6'd39: h_idx = 6'd47;
            6'd40: h_idx = 6'd19;
            6'd41: h_idx = 6'd18;
            6'd42: h_idx = 6'd29;
            6'd43: h_idx = 6'd28;
            6'd44: h_idx = 6'd35;
            6'd45: h_idx = 6'd34;
            6'd46: h_idx = 6'd45;
            6'd47: h_idx = 6'd44;
            6'd48: h_idx = 6'd20;
            6'd49: h_idx = 6'd23;
            6'd50: h_idx = 6'd24;
            6'd51: h_idx = 6'd27;
            6'd52: h_idx = 6'd36;
            6'd53: h_idx = 6'd39;
            6'd54: h_idx = 6'd40;
            6'd55: h_idx = 6'd43;
            6'd56: h_idx = 6'd21;
            6'd57: h_idx = 6'd22;
            6'd58: h_idx = 6'd25;
            6'd59: h_idx = 6'd26;
            6'd60: h_idx = 6'd37;
            6'd61: h_idx = 6'd38;
            6'd62: h_idx = 6'd41;
            6'd63: h_idx = 6'd42;
            default: h_idx = 6'd0;
        endcase
    end
endmodule
