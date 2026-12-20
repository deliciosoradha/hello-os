`ifndef URAM_TS_SLOTS
`define URAM_TS_SLOTS 64
`endif

// hello_soc.v v3 — UART/GPIO/WDT + URAM-GPU + URAM Treeseracto 108 KiB
// Mapa MMIO (offset desde 0x4000_0000):
//   0x0000..0x2004  Periféricos v2 intactos (datos legacy en byte bajo, lecturas zero-extended)
//   0x3000..0x33FC  URAM drop-in: 256 x 32-bit, 4 bancos zero-copy + Hilbert-2D
//   0x4000..0x400C  GPU_CTRL/CFG/ACC/CYCLES (CTRL[4:2] = ADD/SUB/MUL configurable)
//   0x20000..(0x20000 + 16*TS_SLOTS*27*4 - 1)
//                   URAM Treeseracto: 16 vértices Q4, slots de 108 B, 32 bits por acceso
module hello_soc #(
    parameter CLK_DIV      = 434,
    parameter WDT_TIMEOUT  = 32'd50000000,
    parameter TS_SLOTS     = `URAM_TS_SLOTS // 64 = 108 KiB; 2..4 para ASIC sin macro SRAM
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        bus_valid,
    input  wire        bus_we,
    input  wire        bus_re,
    input  wire [17:0] bus_addr,
    input  wire [31:0] bus_wdata,
    output wire        bus_ready,
    output reg  [31:0] bus_rdata,
    output wire        uart_tx,
    input  wire        uart_rx,
    output wire [7:0]  gpio,
    output wire        kill_n,
    output wire        gpu_busy,
    output wire        gpu_done
);
    localparam integer TS_BYTES = 16 * TS_SLOTS * 27 * 4;
    localparam [17:0]  TS_BASE  = 18'h20000;

    wire       tx_start = bus_valid & bus_we & (bus_addr == 18'h0000);
    wire       rx_read  = bus_valid & bus_re & (bus_addr == 18'h0008);
    wire       tx_busy;
    wire       rx_valid;
    wire [7:0] rx_data;

    reg  [7:0]  gpio_r;
    reg         wdt_armed;
    reg         wdt_fault;
    reg  [31:0] wdt_cnt;

    wire is_uram = bus_valid && (bus_addr[17:16] == 2'd0) && (bus_addr[15:12] == 4'h3);
    wire is_gpu  = bus_valid && (bus_addr[17:16] == 2'd0) && (bus_addr[15:12] == 4'h4);
    wire is_ts   = bus_valid && (bus_addr >= TS_BASE) &&
                   (bus_addr < (TS_BASE + TS_BYTES));

    wire        tile_ready;
    wire [31:0] tile_rdata;
    wire        tile_swizzle_en;

    assign gpio      = gpio_r;
    assign kill_n    = ~wdt_fault;
    assign bus_ready = (is_uram || is_gpu) ? tile_ready :
                       is_ts ? ts_ready : 1'b1;

    // Lectura de periféricos legacy y de las dos ventanas URAM.
    always @(*) begin
        bus_rdata = 32'h00000000;
        if (bus_re) begin
            if (is_uram || is_gpu) begin
                bus_rdata = tile_rdata;
            end else if (is_ts) begin
                bus_rdata = ts_host_rdata;
            end else begin
                case (bus_addr)
                    18'h0004: bus_rdata = {27'd0, gpu_done, gpu_busy, wdt_fault, rx_valid, tx_busy};
                    18'h0008: bus_rdata = {24'd0, rx_data};
                    18'h1000: bus_rdata = {24'd0, gpio_r};
                    18'h2004: bus_rdata = {30'd0, wdt_fault, wdt_armed};
                    default:  bus_rdata = 32'h00000000;
                endcase
            end
        end
    end

    // Registros GPIO y Watchdog Hardware (fail-closed), compatibles con v2.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            gpio_r    <= 8'h00;
            wdt_armed <= 1'b0;
            wdt_fault <= 1'b0;
            wdt_cnt   <= 32'd0;
        end else begin
            if (bus_valid && bus_we && (bus_addr == 18'h1000)) begin
                gpio_r <= bus_wdata[7:0];
            end

            if (bus_valid && bus_we && (bus_addr == 18'h2000)) begin
                if (bus_wdata[7:0] == 8'h5A) begin
                    wdt_armed <= 1'b1;
                    wdt_cnt   <= 32'd0;
                end else if (bus_wdata[7:0] == 8'hA5) begin
                    if (!wdt_fault) begin
                        wdt_cnt <= 32'd0;
                    end
                end else if (bus_wdata[7:0] == 8'hFF) begin
                    wdt_fault <= 1'b1;
                end
            end else if (wdt_armed && !wdt_fault) begin
                if (wdt_cnt >= WDT_TIMEOUT - 1) begin
                    wdt_fault <= 1'b1;
                end else begin
                    wdt_cnt <= wdt_cnt + 32'd1;
                end
            end
        end
    end

    uart_tx #(.CLK_DIV(CLK_DIV)) u_uart_tx (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_start (tx_start),
        .tx_data  (bus_wdata[7:0]),
        .tx_busy  (tx_busy),
        .tx       (uart_tx)
    );

    uart_rx #(.CLK_DIV(CLK_DIV)) u_uart_rx (
        .clk      (clk),
        .rst_n    (rst_n),
        .rx       (uart_rx),
        .rx_read  (rx_read),
        .rx_data  (rx_data),
        .rx_valid (rx_valid)
    );

    hello_uram_tile u_uram_gpu (
        .clk           (clk),
        .rst_n         (rst_n),
        .kill_n        (kill_n),
        .uram_sel      (is_uram),
        .gpu_sel       (is_gpu),
        .bus_we        (bus_we),
        .bus_re        (bus_re),
        .addr_lo       (bus_addr[11:0]),
        .wdata         (bus_wdata),
        .tile_ready    (tile_ready),
        .tile_rdata    (tile_rdata),
        .gpu_busy      (gpu_busy),
        .gpu_done      (gpu_done),
        .swizzle_state (tile_swizzle_en)
    );

    // Traducción exacta de la ventana plana 108 KiB a Q4 + slot + palabra.
    // word_index = 0..27647 con TS_SLOTS=64; no se aceptan accesos fuera del modo mini ASIC.
    wire [17:0] ts_offset      = bus_addr - TS_BASE;
    wire [14:0] ts_word_index  = ts_offset[16:2];
    wire [9:0]  ts_slot_global = ts_word_index / 27;
    wire [3:0]  ts_vertex      = ts_slot_global / TS_SLOTS;
    wire [5:0]  ts_slot        = ts_slot_global % TS_SLOTS;
    wire [4:0]  ts_word        = ts_word_index % 27;

    reg         ts_rd_phase;
    wire        ts_read_req  = is_ts && bus_re;
    wire        ts_write_req = is_ts && bus_we;
    wire        ts_ready     = ts_read_req ? ts_rd_phase : 1'b1;
    wire        ts_host_en   = ts_write_req || (ts_read_req && !ts_rd_phase);
    wire [31:0] ts_host_rdata;
    wire        ts_host_stall;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ts_rd_phase <= 1'b0;
        end else if (ts_read_req && !ts_rd_phase) begin
            ts_rd_phase <= 1'b1;
        end else begin
            ts_rd_phase <= 1'b0;
        end
    end

    uram_treeseracto_108k #(
        .SLOTS_PER_VERTEX (TS_SLOTS),
        .WORDS_PER_SLOT   (27)
    ) u_treeseracto (
        .clk         (clk),
        .rst_n       (rst_n),
        .swizzle_en  (tile_swizzle_en),
        .host_en     (ts_host_en),
        .host_we     (ts_write_req),
        .host_vertex (ts_vertex),
        .host_slot   (ts_slot),
        .host_word   (ts_word),
        .host_wdata  (bus_wdata),
        .host_rdata  (ts_host_rdata),
        .host_stall  (ts_host_stall),
        .gpu_en      (1'b0),
        .gpu_we      (1'b0),
        .gpu_vertex  (4'd0),
        .gpu_slot    (6'd0),
        .gpu_word    (5'd0),
        .gpu_wdata   (32'd0),
        .gpu_rdata   ()
    );
endmodule
