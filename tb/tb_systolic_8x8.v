`timescale 1ns/1ps
// tb_systolic_8x8.v — Verificación bit-exacta GEMM 8x8 INT8 (64 acumuladores) + kill_n fail-closed
module tb_systolic_8x8;
    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    reg         kill_n = 1'b1;
    reg         en = 1'b0;
    reg         clear_acc = 1'b0;
    reg  [63:0] a_west = 64'd0;
    reg  [63:0] b_north = 64'd0;
    reg  [2:0]  rd_row = 3'd0;
    reg  [2:0]  rd_col = 3'd0;
    wire [31:0] rd_acc;
    wire        active;

    systolic_8x8_int8 u_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .kill_n    (kill_n),
        .en        (en),
        .clear_acc (clear_acc),
        .a_west    (a_west),
        .b_north   (b_north),
        .rd_row    (rd_row),
        .rd_col    (rd_col),
        .rd_acc    (rd_acc),
        .active    (active)
    );

    always #5 clk = ~clk;

    reg signed [7:0]  A [0:7][0:7];
    reg signed [7:0]  B [0:7][0:7];
    reg signed [31:0] C_ref [0:7][0:7];

    integer r, c, k, t;
    integer pass_cnt = 0;
    integer fail_cnt = 0;
    integer idx_a, idx_b;

    initial begin
        // Inicializar matrices A y B con valores INT8 positivos y negativos
        for (r = 0; r < 8; r = r + 1) begin
            for (c = 0; c < 8; c = c + 1) begin
                A[r][c] = ((r * 3 + c * 5) % 13) - 6;
                B[r][c] = ((r * 7 + c * 2) % 11) - 5;
                C_ref[r][c] = 32'sd0;
            end
        end

        // Referencia dorada C_ref = A * B
        for (r = 0; r < 8; r = r + 1) begin
            for (c = 0; c < 8; c = c + 1) begin
                for (k = 0; k < 8; k = k + 1) begin
                    C_ref[r][c] = C_ref[r][c] + (A[r][k] * B[k][c]);
                end
            end
        end

        rst_n = 1'b0;
        kill_n = 1'b1;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;

        // Alimentar olas diagonales (skewed) durante 8 + 7 + 7 = 22 ciclos
        en = 1'b1;
        for (t = 0; t < 22; t = t + 1) begin
            @(negedge clk);
            for (r = 0; r < 8; r = r + 1) begin
                idx_a = t - r;
                if (idx_a >= 0 && idx_a < 8)
                    a_west[8*r +: 8] = A[r][idx_a];
                else
                    a_west[8*r +: 8] = 8'sd0;
            end
            for (c = 0; c < 8; c = c + 1) begin
                idx_b = t - c;
                if (idx_b >= 0 && idx_b < 8)
                    b_north[8*c +: 8] = B[idx_b][c];
                else
                    b_north[8*c +: 8] = 8'sd0;
            end
            @(posedge clk);
        end
        @(negedge clk);
        en = 1'b0;
        a_west  = 64'd0;
        b_north = 64'd0;
        @(posedge clk);

        // Verificar los 64 acumuladores C[r][c] bit-exactos
        for (r = 0; r < 8; r = r + 1) begin
            for (c = 0; c < 8; c = c + 1) begin
                rd_row = r[2:0];
                rd_col = c[2:0];
                #1;
                if ($signed(rd_acc) === C_ref[r][c]) begin
                    pass_cnt = pass_cnt + 1;
                end else begin
                    fail_cnt = fail_cnt + 1;
                    $display("[FAIL] C[%0d][%0d]: got=%0d exp=%0d", r, c, $signed(rd_acc), C_ref[r][c]);
                end
            end
        end
        $display("[INFO] GEMM 8x8 INT8 (64 MACs = 128 ops/ciclo) checked: pass=%0d fail=%0d", pass_cnt, fail_cnt);

        // Verificar contención fail-closed (kill_n=0 limpia acumuladores y apaga active)
        @(negedge clk);
        kill_n = 1'b0;
        en = 1'b1;
        @(posedge clk);
        #1;
        rd_row = 3'd3; rd_col = 3'd4; #1;
        if (rd_acc === 32'd0 && active === 1'b0) begin
            pass_cnt = pass_cnt + 1;
            $display("[PASS] KILL_N_FAIL_CLOSED: acc cleared and active=0");
        end else begin
            fail_cnt = fail_cnt + 1;
            $display("[FAIL] KILL_N_FAIL_CLOSED: acc=%0d active=%0d", rd_acc, active);
        end

        $display("RESULT pass=%0d fail=%0d", pass_cnt, fail_cnt);
        if (fail_cnt != 0) $fatal(1, "FAIL");
        $finish;
    end
endmodule
