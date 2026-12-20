`ifndef URAM_TS_SLOTS
`define URAM_TS_SLOTS 64
`endif

// uram_treeseracto_108k.v — URAM Unificada en Treeseracto 4D (108 KiB exactos, 1008 símbolos + 16 raíces)
//
// Geometría exacta por defecto (FPGA BRAM inferida):
//   - 16 vértices Q4 ({w,z,y,x}) = 16 bancos BRAM independientes (* ram_style = "block" *)
//   - 64 slots por vértice (slot 0 = raíz/directorio, slots 1..63 = 63 símbolos activos)
//     => 16 * 63 = 1008 símbolos activos + 16 raíces = 1024 slots totales
//   - 27 palabras de 32-bit por slot = 108 bytes/slot (alineado con hk1/mod108)
//     => 1024 * 108 B = 110,592 bytes = 108 KiB exactos
//   - Generador de dirección 0-DSP: slot * 27 = (slot << 5) - (slot << 2) - slot
//
// Para síntesis ASIC en OpenROAD sin macro SRAM externa, ajustar SLOTS_PER_VERTEX=4.
module uram_treeseracto_108k #(
    parameter SLOTS_PER_VERTEX = `URAM_TS_SLOTS, // 64 en FPGA (108 KiB); 2..4 en OpenROAD sin macro SRAM
    parameter WORDS_PER_SLOT   = 27    // 27 x 32-bit = 108 bytes/slot exactos
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        swizzle_en,     // 1 = Hilbert-2D 8x8 dentro de cada vértice (slot 0 invariante)
    // Puerto Host (ARM Cortex-M4 / AHB-Lite)
    input  wire        host_en,
    input  wire        host_we,
    input  wire [3:0]  host_vertex,    // Coordenada Q4 {w,z,y,x}
    input  wire [5:0]  host_slot,      // 0 = raíz de vértice, 1..63 = símbolo
    input  wire [4:0]  host_word,      // 0..26 (palabra de 32 bits dentro del símbolo de 108 B)
    input  wire [31:0] host_wdata,
    output reg  [31:0] host_rdata,
    output wire        host_stall,     // 1 solo si Host y GPU colisionan en el MISMO vértice Q4
    // Puerto GPU (SIMD / Tensor core, prioridad en conflicto de banco)
    input  wire        gpu_en,
    input  wire        gpu_we,
    input  wire [3:0]  gpu_vertex,
    input  wire [5:0]  gpu_slot,
    input  wire [4:0]  gpu_word,
    input  wire [31:0] gpu_wdata,
    output reg  [31:0] gpu_rdata
);
    localparam integer BANK_WORDS = SLOTS_PER_VERTEX * WORDS_PER_SLOT; // 64 * 27 = 1728 palabras/banco

    // Swizzle Hilbert-2D 8x8 por vértice (mantiene slot 0 -> 0 como raíz)
    wire [5:0] host_hslot, gpu_hslot;
    hilbert_8x8 u_host_hilb (.x(host_slot[2:0]), .y(host_slot[5:3]), .h_idx(host_hslot));
    hilbert_8x8 u_gpu_hilb  (.x(gpu_slot[2:0]),  .y(gpu_slot[5:3]),  .h_idx(gpu_hslot));

    wire [5:0] host_eff_slot = swizzle_en ? host_hslot : host_slot;
    wire [5:0] gpu_eff_slot  = swizzle_en ? gpu_hslot  : gpu_slot;

    // Generador de dirección 0-DSP: slot * 27 + word = (slot<<5) - (slot<<2) - slot + word
    wire [10:0] host_slot_x27 = ({host_eff_slot, 5'd0}) - ({3'd0, host_eff_slot, 2'd0}) - ({5'd0, host_eff_slot});
    wire [10:0] gpu_slot_x27  = ({gpu_eff_slot,  5'd0}) - ({3'd0, gpu_eff_slot,  2'd0}) - ({5'd0, gpu_eff_slot});

    wire [10:0] host_bank_addr = host_slot_x27 + {6'd0, host_word};
    wire [10:0] gpu_bank_addr  = gpu_slot_x27  + {6'd0, gpu_word};

    // Arbitraje por vértice: cero conflicto cuando Host y GPU acceden a vértices distintos
    wire same_vertex_conflict = host_en && gpu_en && (host_vertex == gpu_vertex);
    assign host_stall = same_vertex_conflict;

    // 16 bancos BRAM independientes (1 por vértice del Teseracto Q4)
    wire [31:0] bank_rdata [0:15];
    reg  [3:0]  host_vertex_q;
    reg  [3:0]  gpu_vertex_q;

    genvar v;
    generate
        for (v = 0; v < 16; v = v + 1) begin : g_vertex
            (* ram_style = "block" *) reg [31:0] mem [0:BANK_WORDS-1];
            reg [31:0] rdata_r;

            wire gpu_hit  = gpu_en && (gpu_vertex == v[3:0]);
            wire host_hit = host_en && !same_vertex_conflict && (host_vertex == v[3:0]);

            wire        port_en    = gpu_hit || host_hit;
            wire        port_we    = gpu_hit ? gpu_we         : host_we;
            wire [10:0] port_addr  = gpu_hit ? gpu_bank_addr  : host_bank_addr;
            wire [31:0] port_wdata = gpu_hit ? gpu_wdata      : host_wdata;

            always @(posedge clk) begin
                if (port_en) begin
                    if (port_we) begin
                        mem[port_addr] <= port_wdata;
                    end
                    rdata_r <= mem[port_addr];
                end
            end

            assign bank_rdata[v] = rdata_r;
        end
    endgenerate

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            host_vertex_q <= 4'd0;
            gpu_vertex_q  <= 4'd0;
        end else begin
            if (host_en && !same_vertex_conflict) host_vertex_q <= host_vertex;
            if (gpu_en)                           gpu_vertex_q  <= gpu_vertex;
        end
    end

    always @(*) begin
        host_rdata = bank_rdata[host_vertex_q];
        gpu_rdata  = bank_rdata[gpu_vertex_q];
    end
endmodule
