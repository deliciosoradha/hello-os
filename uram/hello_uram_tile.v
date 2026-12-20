// hello_uram_tile.v — Subsistema GPU + Unified RAM (URAM) 4 bancos zero-copy + Hilbert-2D Swizzle
// Diseñado como tile acoplado al bus interno de hello_soc v3 (sin duplicar el Watchdog).
//
// Offset relativo al tile:
//   is_uram (0x3000..0x33FC): Ventana directa URAM (256 x 32-bit, zero-copy CPU <-> GPU)
//   is_gpu  (0x4000..0x400C):
//     +0x0 GPU_CTRL   (W: bit0=start, bit1=swizzle_en | R: bit0=busy, bit1=done, bit2=swizzle_en, bit3=kill_latched)
//     +0x4 GPU_CFG    (W: {vec_len[7:0], base_out[7:0], base_b[7:0], base_a[7:0]})
//     +0x8 GPU_ACC    (R: acumulador 32-bit)
//     +0xC GPU_CYCLES (R: ciclos de ejecución del último kernel GPU)
module hello_uram_tile (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        kill_n,       // 1 = normal, 0 = contención fail-closed (bloquea GPU)
    // Interfaz hacia hello_soc
    input  wire        uram_sel,
    input  wire        gpu_sel,
    input  wire        bus_we,
    input  wire        bus_re,
    input  wire [11:0] addr_lo,      // bus_addr[11:0]
    input  wire [31:0] wdata,
    output wire        tile_ready,
    output wire [31:0] tile_rdata,
    // Estado externo
    output wire        gpu_busy,
    output wire        gpu_done,
    output wire        swizzle_state
);
    reg        swizzle_en;
    reg [1:0]  op_mode;               // 00=DOT, 01=ADD, 10=SUB, 11=MUL
    assign     swizzle_state = swizzle_en;
    reg [7:0]  base_a, base_b, base_out, vec_len;
    reg        cmd_start_pulse;
    reg        uram_rd_phase;        // 1-cycle wait state para lectura síncrona de SRAM

    // Hilbert-2D swizzle (order-4, 16x16 = 256 palabras; compatible con hk1/rtl/hilbert2d.v)
    wire [7:0] linear_idx = addr_lo[9:2];
    wire [7:0] hilb_idx;
    hilbert_swizzle u_swz (
        .x     (linear_idx[3:0]),
        .y     (linear_idx[7:4]),
        .h_idx (hilb_idx)
    );
    wire [7:0] host_uram_addr = swizzle_en ? hilb_idx : linear_idx;

    wire [31:0] uram_host_rdata;
    wire        uram_host_stall;
    wire        gpu_en, gpu_we;
    wire [7:0]  gpu_addr;
    wire [31:0] gpu_wdata, gpu_rdata;
    wire [31:0] gpu_acc;
    wire [15:0] gpu_cycles;

    // AHB-Lite wait-state control:
    // - Escritura URAM: lista en 1 ciclo salvo conflicto de banco con GPU (uram_host_stall)
    // - Lectura URAM: 1 ciclo para registrar salida de SRAM (uram_rd_phase==1) + stall de banco
    // - Registros GPU: 1 ciclo (combinacional)
    wire uram_read_req  = uram_sel && bus_re;
    wire uram_write_req = uram_sel && bus_we;
    wire uram_en_pulse  = uram_write_req || (uram_read_req && !uram_rd_phase);

    assign tile_ready = uram_read_req  ? uram_rd_phase :
                        uram_write_req ? !uram_host_stall :
                        1'b1;

    uram_banked_sram u_uram (
        .clk        (clk),
        .rst_n      (rst_n),
        .host_en    (uram_en_pulse),
        .host_we    (uram_write_req),
        .host_addr  (host_uram_addr),
        .host_wdata (wdata),
        .host_rdata (uram_host_rdata),
        .host_stall (uram_host_stall),
        .gpu_en     (gpu_en),
        .gpu_we     (gpu_we),
        .gpu_addr   (gpu_addr),
        .gpu_wdata  (gpu_wdata),
        .gpu_rdata  (gpu_rdata)
    );

    gpu_simd_core u_gpu (
        .clk         (clk),
        .rst_n       (rst_n),
        .cmd_start   (cmd_start_pulse && kill_n),
        .base_a      (base_a),
        .base_b      (base_b),
        .base_out    (base_out),
        .vec_len     (vec_len),
        .op_mode     (op_mode),
        .busy        (gpu_busy),
        .done        (gpu_done),
        .acc_out     (gpu_acc),
        .perf_cycles (gpu_cycles),
        .gpu_en      (gpu_en),
        .gpu_we      (gpu_we),
        .gpu_addr    (gpu_addr),
        .gpu_wdata   (gpu_wdata),
        .gpu_rdata   (gpu_rdata)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            swizzle_en      <= 1'b0;
            op_mode         <= 2'd0;
            base_a          <= 8'd0;
            base_b          <= 8'd0;
            base_out        <= 8'd0;
            vec_len         <= 8'd0;
            cmd_start_pulse <= 1'b0;
            uram_rd_phase   <= 1'b0;
        end else begin
            cmd_start_pulse <= 1'b0;

            // Fase de lectura síncrona de URAM
            if (uram_read_req && !uram_rd_phase && !uram_host_stall) begin
                uram_rd_phase <= 1'b1;
            end else if (uram_rd_phase) begin
                uram_rd_phase <= 1'b0;
            end

            // Escritura de registros GPU en 0x4000_4000..0x4000_4004
            if (gpu_sel && bus_we) begin
                case (addr_lo[3:0])
                    4'h0: begin
                        cmd_start_pulse <= wdata[0];
                        swizzle_en      <= wdata[1];
                        op_mode         <= wdata[4:3];
                    end
                    4'h4: begin
                        base_a   <= wdata[7:0];
                        base_b   <= wdata[15:8];
                        base_out <= wdata[23:16];
                        vec_len  <= wdata[31:24];
                    end
                    default: ;
                endcase
            end
        end
    end

    reg [31:0] gpu_rdata_comb;
    always @(*) begin
        gpu_rdata_comb = 32'd0;
        case (addr_lo[3:0])
            4'h0: gpu_rdata_comb = {26'd0, ~kill_n, op_mode, swizzle_en, gpu_done, gpu_busy};
            4'h4: gpu_rdata_comb = {vec_len, base_out, base_b, base_a};
            4'h8: gpu_rdata_comb = gpu_acc;
            4'hC: gpu_rdata_comb = {16'd0, gpu_cycles};
            default: gpu_rdata_comb = 32'd0;
        endcase
    end

    assign tile_rdata = uram_sel ? uram_host_rdata : gpu_rdata_comb;
endmodule
