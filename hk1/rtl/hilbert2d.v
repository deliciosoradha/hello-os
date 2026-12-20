// HK-1 — 2D Hilbert index, parameterised order
// ORDER=4 -> 16x16 grid, 8-bit index (used by HK-1 rev1 pin budget)
// ORDER=8 -> 256x256 grid, 16-bit index (validated in simulation, rev2 silicon)
// Standard xy2d construction: quadrant bits MSB->LSB, rotate the sub-quadrant,
// accumulate s^2 * ((3*rx) ^ ry). Only 2D; the N-dimensional generalisation
// claimed by Hello OS is NOT implemented here.
`default_nettype none

module hilbert2d #(
    parameter integer ORDER = 8
) (
    input  wire [ORDER-1:0] x_in,
    input  wire [ORDER-1:0] y_in,
    output wire [2*ORDER-1:0] d_out
);
    localparam integer N = (1 << ORDER);

    function [2*ORDER-1:0] xy2d;
        input [ORDER-1:0] x0;
        input [ORDER-1:0] y0;
        integer i;
        reg [2*ORDER-1:0] d;
        reg [2*ORDER-1:0] x;
        reg [2*ORDER-1:0] y;
        reg [2*ORDER-1:0] s;
        reg [2*ORDER-1:0] tmp;
        reg               rx;
        reg               ry;
        begin
            d = 0;
            x = x0;
            y = y0;
            for (i = ORDER - 1; i >= 0; i = i - 1) begin
                s  = 1 << i;
                rx = ((x & s) != 0);
                ry = ((y & s) != 0);
                d  = d + (s * s) * ((3 * rx) ^ ry);
                if (ry == 1'b0) begin
                    if (rx == 1'b1) begin
                        x = N - 1 - x;
                        y = N - 1 - y;
                    end
                    tmp = x;
                    x   = y;
                    y   = tmp;
                end
            end
            xy2d = d;
        end
    endfunction

    assign d_out = xy2d(x_in, y_in);
endmodule

`default_nettype wire
