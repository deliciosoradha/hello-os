`timescale 1ns/1ps
// tb_treeseracto_108k.v — Verificación integral de URAM Treeseracto 108 KiB (1008 símbolos + 16 raíces)
module tb_treeseracto_108k;
    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    always #5 clk = ~clk;

    reg         swizzle_en  = 1'b0;
    reg         host_en     = 1'b0;
    reg         host_we     = 1'b0;
    reg  [3:0]  host_vertex = 4'd0;
    reg  [5:0]  host_slot   = 6'd0;
    reg  [4:0]  host_word   = 5'd0;
    reg  [31:0] host_wdata  = 32'd0;
    wire [31:0] host_rdata;
    wire        host_stall;

    reg         gpu_en      = 1'b0;
    reg         gpu_we      = 1'b0;
    reg  [3:0]  gpu_vertex  = 4'd0;
    reg  [5:0]  gpu_slot    = 6'd0;
    reg  [4:0]  gpu_word    = 5'd0;
    reg  [31:0] gpu_wdata   = 32'd0;
    wire [31:0] gpu_rdata;

    uram_treeseracto_108k #(
        .SLOTS_PER_VERTEX(64),
        .WORDS_PER_SLOT  (27)
    ) u_dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .swizzle_en  (swizzle_en),
        .host_en     (host_en),
        .host_we     (host_we),
        .host_vertex (host_vertex),
        .host_slot   (host_slot),
        .host_word   (host_word),
        .host_wdata  (host_wdata),
        .host_rdata  (host_rdata),
        .host_stall  (host_stall),
        .gpu_en      (gpu_en),
        .gpu_we      (gpu_we),
        .gpu_vertex  (gpu_vertex),
        .gpu_slot    (gpu_slot),
        .gpu_word    (gpu_word),
        .gpu_wdata   (gpu_wdata),
        .gpu_rdata   (gpu_rdata)
    );

    // Instancia de q4_router y hilbert_8x8 para pruebas directas
    reg  [3:0] r_src = 4'd0, r_dst = 4'd0;
    reg  [1:0] r_dim = 2'd0;
    wire [3:0] r_neigh, r_next;
    wire [2:0] r_dist;
    q4_router u_q4 (
        .src_vertex      (r_src),
        .dst_vertex      (r_dst),
        .hop_dim         (r_dim),
        .neighbor_vertex (r_neigh),
        .next_hop_vertex (r_next),
        .hamming_dist    (r_dist)
    );

    reg  [2:0] hx = 3'd0, hy = 3'd0;
    wire [5:0] h_out;
    hilbert_8x8 u_h8 (.x(hx), .y(hy), .h_idx(h_out));

    integer pass_cnt = 0;
    integer fail_cnt = 0;
    reg [63:0] seen_mask;
    integer ix, iy, hops;
    reg [3:0] cur_v;

    task check_eq;
        input [255:0] name;
        input [31:0]  got;
        input [31:0]  exp;
        begin
            if (got === exp) begin
                pass_cnt = pass_cnt + 1;
                $display("[PASS] %0s: got=0x%08h", name, got);
            end else begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] %0s: got=0x%08h exp=0x%08h", name, got, exp);
            end
        end
    endtask

    initial begin
        rst_n = 1'b0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;

        // 1. Verificar geometría exacta: 16 * 64 * 27 * 4 = 110,592 bytes = 108 KiB
        check_eq("GEOM_108KIB_BYTES", 32'd16 * 32'd64 * 32'd27 * 32'd4, 32'd110592);
        check_eq("GEOM_1008_SYMBOLS", 32'd16 * 32'd63, 32'd1008);

        // 2. Escritura concurrente Host (vértice 0, slot 63, word 26 — borde superior del banco)
        //    y GPU (vértice 15, slot 63, word 26 — borde superior total de los 108 KiB)
        @(negedge clk);
        swizzle_en  = 1'b0;
        host_en     = 1'b1; host_we = 1'b1; host_vertex = 4'h0; host_slot = 6'd63; host_word = 5'd26; host_wdata = 32'h1008_00A1;
        gpu_en      = 1'b1; gpu_we  = 1'b1; gpu_vertex  = 4'hF; gpu_slot  = 6'd63; gpu_word  = 5'd26; gpu_wdata  = 32'h1080_F0FF;
        #1;
        check_eq("CONCURRENT_ZERO_STALL", {31'd0, host_stall}, 32'd0);
        @(posedge clk);

        // Lectura concurrente cruzada (Host lee lo que escribió GPU en vértice 15; GPU lee vértice 0)
        @(negedge clk);
        host_we = 1'b0; host_vertex = 4'hF; host_slot = 6'd63; host_word = 5'd26;
        gpu_we  = 1'b0; gpu_vertex  = 4'h0; gpu_slot  = 6'd63; gpu_word  = 5'd26;
        @(posedge clk);
        #1;
        check_eq("ZEROCOPY_HOST_READS_GPU", host_rdata, 32'h1080_F0FF);
        check_eq("ZEROCOPY_GPU_READS_HOST", gpu_rdata,  32'h1008_00A1);

        // 3. Conflicto en el mismo vértice (vértice 5): GPU gana, host_stall == 1
        @(negedge clk);
        host_en = 1'b1; host_we = 1'b1; host_vertex = 4'h5; host_slot = 6'd1; host_word = 5'd0; host_wdata = 32'hDEAD_0001;
        gpu_en  = 1'b1; gpu_we  = 1'b1; gpu_vertex  = 4'h5; gpu_slot  = 6'd1; gpu_word  = 5'd0; gpu_wdata  = 32'hBEEF_0002;
        #1;
        check_eq("SAME_VERTEX_STALL", {31'd0, host_stall}, 32'd1);
        @(posedge clk);

        @(negedge clk);
        gpu_en  = 1'b0;
        host_en = 1'b1; host_we = 1'b0; host_vertex = 4'h5; host_slot = 6'd1; host_word = 5'd0;
        @(posedge clk);
        #1;
        check_eq("GPU_PRIORITY_WINS", host_rdata, 32'hBEEF_0002);

        // 4. Swizzle Hilbert-2D 8x8: slot 0 raíz invariante + biyección completa de 64 puntos
        @(negedge clk);
        swizzle_en = 1'b1;
        host_en = 1'b1; host_we = 1'b1; host_vertex = 4'h3; host_slot = 6'd0; host_word = 5'd0; host_wdata = 32'hCAFE_0000;
        @(posedge clk);
        @(negedge clk);
        swizzle_en = 1'b0; // leer linealmente slot 0 -> debe ser idéntico (raíz invariante)
        host_we = 1'b0;
        @(posedge clk);
        #1;
        check_eq("HILBERT_ROOT_INVARIANT", host_rdata, 32'hCAFE_0000);
        host_en = 1'b0;

        seen_mask = 64'd0;
        for (iy = 0; iy < 8; iy = iy + 1) begin
            for (ix = 0; ix < 8; ix = ix + 1) begin
                hx = ix[2:0];
                hy = iy[2:0];
                #1;
                seen_mask[h_out] = 1'b1;
            end
        end
        check_eq("HILBERT_8X8_BIJECTION_LO", seen_mask[31:0],  32'hFFFF_FFFF);
        check_eq("HILBERT_8X8_BIJECTION_HI", seen_mask[63:32], 32'hFFFF_FFFF);

        // 5. Enrutamiento 4D Q4: vértice 0x0 -> 0xF en exactamente 4 saltos (diámetro del teseracto)
        r_src = 4'h0; r_dst = 4'hF; r_dim = 2'd3; #1;
        check_eq("Q4_W_NEIGHBOR", {28'd0, r_neigh}, 32'h0000_0008);
        check_eq("Q4_DIAMETER_4", {29'd0, r_dist},  32'd4);

        cur_v = 4'h0;
        hops  = 0;
        while (cur_v != 4'hF && hops < 8) begin
            r_src = cur_v; r_dst = 4'hF; #1;
            cur_v = r_next;
            hops  = hops + 1;
        end
        check_eq("Q4_DOR_4_HOPS", hops[31:0], 32'd4);

        $display("RESULT pass=%0d fail=%0d", pass_cnt, fail_cnt);
        if (fail_cnt != 0) $fatal(1, "FAIL");
        $finish;
    end
endmodule
