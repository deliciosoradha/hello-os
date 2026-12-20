// uram_banked_sram.v — SRAM Unificada de 4 bancos (zero-copy entre CPU Host y GPU SIMD)
// Cada banco tiene 64 palabras x 32 bits (256 palabras = 1 KB total; escalable con macros OpenRAM/FakeRAM).
// Soporta acceso concurrente en el mismo ciclo cuando Host (Puerto A) y GPU (Puerto B)
// apuntan a bancos distintos; si colisionan en el mismo banco, el árbitro da prioridad a la GPU
// y retiene 1 ciclo al Host (host_stall=1).
module uram_banked_sram (
    input  wire        clk,
    input  wire        rst_n,
    // Puerto A: Host CPU (zero-copy)
    input  wire        host_en,
    input  wire        host_we,
    input  wire [7:0]  host_addr,   // [1:0]=bank, [7:2]=row (o swizzled Hilbert)
    input  wire [31:0] host_wdata,
    output reg  [31:0] host_rdata,
    output wire        host_stall,
    // Puerto B: GPU SIMD Core (zero-copy, acceso directo a los mismos bancos)
    input  wire        gpu_en,
    input  wire        gpu_we,
    input  wire [7:0]  gpu_addr,
    input  wire [31:0] gpu_wdata,
    output reg  [31:0] gpu_rdata
);
    // 4 bancos independientes (sintetizables como registros/SRAM o reemplazables por macros SRAM en 7nm/2nm)
    reg [31:0] bank0 [0:63];
    reg [31:0] bank1 [0:63];
    reg [31:0] bank2 [0:63];
    reg [31:0] bank3 [0:63];

    wire [1:0] h_bank = host_addr[1:0];
    wire [5:0] h_row  = host_addr[7:2];
    wire [1:0] g_bank = gpu_addr[1:0];
    wire [5:0] g_row  = gpu_addr[7:2];

    wire bank_conflict = host_en && gpu_en && (h_bank == g_bank);
    assign host_stall  = bank_conflict;

    // Banco 0
    always @(posedge clk) begin
        if (gpu_en && (g_bank == 2'd0)) begin
            if (gpu_we) bank0[g_row] <= gpu_wdata;
            else        gpu_rdata    <= bank0[g_row];
        end else if (host_en && !bank_conflict && (h_bank == 2'd0)) begin
            if (host_we) bank0[h_row] <= host_wdata;
            else         host_rdata   <= bank0[h_row];
        end
    end

    // Banco 1
    always @(posedge clk) begin
        if (gpu_en && (g_bank == 2'd1)) begin
            if (gpu_we) bank1[g_row] <= gpu_wdata;
            else        gpu_rdata    <= bank1[g_row];
        end else if (host_en && !bank_conflict && (h_bank == 2'd1)) begin
            if (host_we) bank1[h_row] <= host_wdata;
            else         host_rdata   <= bank1[h_row];
        end
    end

    // Banco 2
    always @(posedge clk) begin
        if (gpu_en && (g_bank == 2'd2)) begin
            if (gpu_we) bank2[g_row] <= gpu_wdata;
            else        gpu_rdata    <= bank2[g_row];
        end else if (host_en && !bank_conflict && (h_bank == 2'd2)) begin
            if (host_we) bank2[h_row] <= host_wdata;
            else         host_rdata   <= bank2[h_row];
        end
    end

    // Banco 3
    always @(posedge clk) begin
        if (gpu_en && (g_bank == 2'd3)) begin
            if (gpu_we) bank3[g_row] <= gpu_wdata;
            else        gpu_rdata    <= bank3[g_row];
        end else if (host_en && !bank_conflict && (h_bank == 2'd3)) begin
            if (host_we) bank3[h_row] <= host_wdata;
            else         host_rdata   <= bank3[h_row];
        end
    end
endmodule
