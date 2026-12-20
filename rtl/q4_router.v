// q4_router.v — Enrutador combinacional para Hipercubo 4D (Teseracto Q4, 16 vértices)
// Coordenada de vértice: {w, z, y, x} (4 bits).
// - Vecino a 1 salto en eje dim (0=X, 1=Y, 2=Z, 3=W): vertex ^ (4'b0001 << dim)
// - Siguiente salto hacia dst (dimension-order routing X->Y->Z->W): máx. 4 saltos (diámetro Q4 = 4)
module q4_router (
    input  wire [3:0] src_vertex,
    input  wire [3:0] dst_vertex,
    input  wire [1:0] hop_dim,
    output wire [3:0] neighbor_vertex,
    output reg  [3:0] next_hop_vertex,
    output wire [2:0] hamming_dist
);
    wire [3:0] diff = src_vertex ^ dst_vertex;

    assign neighbor_vertex = src_vertex ^ (4'b0001 << hop_dim);
    assign hamming_dist    = {2'b00, diff[0]} + {2'b00, diff[1]} +
                             {2'b00, diff[2]} + {2'b00, diff[3]};

    // Dimension-Order Routing (DOR): libre de deadlock en Q4
    always @(*) begin
        if      (diff[0]) next_hop_vertex = src_vertex ^ 4'b0001; // eje X
        else if (diff[1]) next_hop_vertex = src_vertex ^ 4'b0010; // eje Y
        else if (diff[2]) next_hop_vertex = src_vertex ^ 4'b0100; // eje Z
        else if (diff[3]) next_hop_vertex = src_vertex ^ 4'b1000; // eje W
        else              next_hop_vertex = src_vertex;           // llegado
    end
endmodule
