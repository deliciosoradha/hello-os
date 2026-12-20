// hilbert_swizzle.v — Mapeo combinacional 2D (x[3:0], y[3:0]) -> índice Hilbert-2D orden 4 (8 bits)
// Permite acceso contiguo 2D sin saltos de fila en la SRAM unificada (0 conflictos en parches 2x2).
module hilbert_swizzle (
    input  wire [3:0] x,
    input  wire [3:0] y,
    output reg  [7:0] h_idx
);
    integer i;
    reg [3:0] cx, cy, tmp;
    reg       rx, ry;

    always @(*) begin
        cx    = x;
        cy    = y;
        h_idx = 8'd0;
        for (i = 3; i >= 0; i = i - 1) begin
            rx = cx[i];
            ry = cy[i];
            h_idx = {h_idx[5:0], rx, (rx ^ ry)};
            if (ry == 1'b0) begin
                if (rx == 1'b1) begin
                    cx = ~cx;
                    cy = ~cy;
                end
                tmp = cx;
                cx  = cy;
                cy  = tmp;
            end
        end
    end
endmodule
