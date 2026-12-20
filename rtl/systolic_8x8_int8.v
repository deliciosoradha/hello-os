// systolic_8x8_int8.v — Arreglo Sistólico 8x8 INT8 (Output-Stationary, 64 MACs = 128 ops/ciclo)
// Diseñado como motor de cómputo de cada vértice Q4 del Treeseracto rumbo a 1 PetaOPS (256 tiles).
//   - 1 arreglo 8x8 @ 2 GHz = 256 GOPS (INT8)
//   - 16 vértices (1 tile Treeseracto) @ 2 GHz = 4.096 TOPS
//   - 256 tiles (Super-Treeseracto Q8) @ 2 GHz = 1.048 PetaOPS
module systolic_8x8_int8 (
    input  wire          clk,
    input  wire          rst_n,
    input  wire          kill_n,      // Contención fail-closed (0 = congela/limpia cómputo)
    input  wire          en,
    input  wire          clear_acc,
    // Entradas empaquetadas: 8 x INT8 con signo por borde (Oeste = A, Norte = B)
    input  wire [63:0]   a_west,      // fila r en a_west[8*r +: 8]
    input  wire [63:0]   b_north,     // col  c en b_north[8*c +: 8]
    // Lectura multiplexada de cualquier acumulador INT32 C[r][c]
    input  wire [2:0]    rd_row,
    input  wire [2:0]    rd_col,
    output wire [31:0]   rd_acc,
    output wire          active
);
    // Registros de propagación sistólica (flujo A -> Este, B -> Sur) y acumuladores INT32
    reg signed [7:0]  a_pipe [0:7][0:7];
    reg signed [7:0]  b_pipe [0:7][0:7];
    reg signed [31:0] acc    [0:7][0:7];

    assign active = en && kill_n;

    integer r, c;
    reg signed [7:0]  a_in_v;
    reg signed [7:0]  b_in_v;
    reg signed [15:0] prod_v;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (r = 0; r < 8; r = r + 1) begin
                for (c = 0; c < 8; c = c + 1) begin
                    a_pipe[r][c] <= 8'sd0;
                    b_pipe[r][c] <= 8'sd0;
                    acc[r][c]    <= 32'sd0;
                end
            end
        end else if (!kill_n || clear_acc) begin
            for (r = 0; r < 8; r = r + 1) begin
                for (c = 0; c < 8; c = c + 1) begin
                    a_pipe[r][c] <= 8'sd0;
                    b_pipe[r][c] <= 8'sd0;
                    acc[r][c]    <= 32'sd0;
                end
            end
        end else if (en) begin
            for (r = 0; r < 8; r = r + 1) begin
                for (c = 0; c < 8; c = c + 1) begin
                    a_in_v = (c == 0) ? $signed(a_west[8*r +: 8])  : a_pipe[r][c-1];
                    b_in_v = (r == 0) ? $signed(b_north[8*c +: 8]) : b_pipe[r-1][c];
                    prod_v = a_in_v * b_in_v;

                    a_pipe[r][c] <= a_in_v;
                    b_pipe[r][c] <= b_in_v;
                    acc[r][c]    <= acc[r][c] + {{16{prod_v[15]}}, prod_v};
                end
            end
        end
    end

    assign rd_acc = acc[rd_row][rd_col];
endmodule
