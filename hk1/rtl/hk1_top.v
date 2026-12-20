// HK-1 top — "Karma Gate" test chip (Tiny Tapeout pinout)
// Level-based command interface (no UART in rev 1):
//   uio_in[2:0]  cmd
//   uio_in[7:3]  arg
//   ui_in[7:0]   data byte
//   uo_out[7:0]  result[7:0]
//   uio_out[7:0] result[15:8] (uio_oe = 8'hFF)
//
// cmd 1 LOAD_NONCE  arg[1:0]=byte index, data=byte
// cmd 2 CHECK_NONCE result = pass (nNonce % 108 == 0)
// cmd 3 RFC_STEP    data=char, arg[3:0]=pos, depth from SET_DEPTH
// cmd 4 HILBERT     arg=x, data=y -> 16-bit index
// cmd 5 STATUS      result = {8'h00, version[3:0], flags[3:0]}
// cmd 6 SET_DEPTH   arg[3:0]=depth
`default_nettype none

module hk1_top (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       clk,
    input  wire       rst_n
);
    localparam [3:0] VERSION = 4'h1;

    wire [2:0] cmd = uio_in[2:0];
    wire [4:0] arg = uio_in[7:3];

    reg [31:0] nonce;
    reg [3:0]  depth;
    reg [1:0]  byte_idx;

    wire        pok_pass;
    wire [7:0]  hilbert_d;
    wire [15:0] rfc_v;

    mod108 u_mod108 (
        .nonce(nonce),
        .pass (pok_pass)
    );

    hilbert2d #(.ORDER(4)) u_hilbert (
        .x_in (arg[3:0]),
        .y_in (ui_in[3:0]),
        .d_out(hilbert_d)
    );

    rfc_mac u_rfc (
        .ch   (ui_in),
        .pos  (arg[3:0]),
        .depth(depth),
        .value(rfc_v)
    );

    reg [15:0] result;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            nonce    <= 32'd0;
            depth    <= 4'd0;
            byte_idx <= 2'd0;
        end else begin
            case (cmd)
                3'd1: begin // LOAD_NONCE
                    byte_idx <= arg[1:0];
                    case (arg[1:0])
                        2'd0: nonce[7:0]   <= ui_in;
                        2'd1: nonce[15:8]  <= ui_in;
                        2'd2: nonce[23:16] <= ui_in;
                        default: nonce[31:24] <= ui_in;
                    endcase
                end
                3'd6: depth <= arg[3:0]; // SET_DEPTH
                default: begin
                    byte_idx <= byte_idx;
                    nonce    <= nonce;
                    depth    <= depth;
                end
            endcase
        end
    end

    always @* begin
        case (cmd)
            3'd2:    result = {15'd0, pok_pass};
            3'd3:    result = rfc_v;
            3'd4:    result = {8'h00, hilbert_d};
            3'd5:    result = {8'h00, VERSION, 3'b000, pok_pass};
            default: result = 16'd0;
        endcase
    end

    assign uo_out  = result[7:0];
    assign uio_out = result[15:8];
    assign uio_oe  = 8'hFF;
endmodule

`default_nettype wire
