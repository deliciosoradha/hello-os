// treeseracto_peta_tile.v — Tile Treeseracto Q4 de 16 vértices sistólicos (2,048 ops/ciclo)
// Parametrizable:
//   NUM_VERTICES = 16 -> 16 x (8x8 INT8) = 1,024 MACs = 2,048 ops/ciclo (4.096 TOPS @ 2 GHz)
//   NUM_VERTICES = 1  -> caracterización rápida de 1 vértice en OpenROAD ASAP7/GT2N
module treeseracto_peta_tile #(
    parameter NUM_VERTICES = 16
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        kill_n,
    input  wire        en,
    input  wire        clear_acc,
    input  wire [3:0]  sel_vertex,
    input  wire [2:0]  rd_row,
    input  wire [2:0]  rd_col,
    // Entradas broadcast/skewed (en chip completo cada vértice lee de su propio banco BRAM 108 KiB)
    input  wire [63:0] a_west,
    input  wire [63:0] b_north,
    output wire [31:0] rd_acc,
    output wire [3:0]  q4_next_hop,
    output wire [2:0]  q4_dist,
    output wire        tile_active
);
    wire [31:0] v_acc    [0:NUM_VERTICES-1];
    wire        v_active [0:NUM_VERTICES-1];

    genvar v;
    generate
        for (v = 0; v < NUM_VERTICES; v = v + 1) begin : g_v
            // Cada vértice puede operar con fase/offset independiente; aquí comparten reloj y kill_n
            systolic_8x8_int8 u_sys (
                .clk       (clk),
                .rst_n     (rst_n),
                .kill_n    (kill_n),
                .en        (en),
                .clear_acc (clear_acc),
                .a_west    (a_west),
                .b_north   (b_north),
                .rd_row    (rd_row),
                .rd_col    (rd_col),
                .rd_acc    (v_acc[v]),
                .active    (v_active[v])
            );
        end
    endgenerate

    // Enrutador Q4 para saltos entre vértices dentro del tile
    q4_router u_q4 (
        .src_vertex      (sel_vertex),
        .dst_vertex      (4'hF),
        .hop_dim         (2'd0),
        .neighbor_vertex (),
        .next_hop_vertex (q4_next_hop),
        .hamming_dist    (q4_dist)
    );

    assign rd_acc      = (sel_vertex < NUM_VERTICES) ? v_acc[sel_vertex] : 32'd0;
    assign tile_active = v_active[0];
endmodule
