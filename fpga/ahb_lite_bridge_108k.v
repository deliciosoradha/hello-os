// ahb_lite_bridge_108k.v — Puente AHB-Lite 32-bit extendido para ventana 108 KiB zero-copy
// Decodifica 0x4000_0000..0x4003_FFFF (18 bits de offset):
//   0x4000_0000..0x4000_FFFF -> Periféricos SoC v3 (UART/GPIO/WDT/GPU_CTRL)
//   0x4002_0000..0x4003_AFFF -> Ventana directa 108 KiB URAM Treeseracto (110,592 bytes)
module ahb_lite_bridge_108k (
    input  wire        hclk,
    input  wire        hresetn,
    input  wire        hsel,
    input  wire [31:0] haddr,
    input  wire [1:0]  htrans,
    input  wire        hwrite,
    input  wire [2:0]  hsize,
    input  wire [31:0] hwdata,
    input  wire        hready_in,
    output wire        hready_out,
    output wire        hresp,
    output wire [31:0] hrdata,
    // Bus interno 32-bit con 18 bits de dirección (256 KiB de espacio MMIO+URAM)
    output wire        bus_valid,
    output wire        bus_we,
    output wire        bus_re,
    output wire [17:0] bus_addr,
    output wire [31:0] bus_wdata,
    input  wire        bus_ready,
    input  wire [31:0] bus_rdata
);
    reg        req_valid;
    reg        req_write;
    reg [17:0] req_addr;

    wire ahb_transfer  = hsel && hready_in && htrans[1];
    wire addr_in_range = (haddr[31:18] == 14'b0100_0000_0000_00); // 0x4000_0000..0x4003_FFFF

    always @(posedge hclk or negedge hresetn) begin
        if (!hresetn) begin
            req_valid <= 1'b0;
            req_write <= 1'b0;
            req_addr  <= 18'd0;
        end else if (hready_in) begin
            req_valid <= ahb_transfer && addr_in_range;
            req_write <= hwrite;
            req_addr  <= haddr[17:0];
        end
    end

    assign bus_valid  = req_valid;
    assign bus_we     = req_valid && req_write;
    assign bus_re     = req_valid && !req_write;
    assign bus_addr   = req_addr;
    assign bus_wdata  = hwdata;
    assign hrdata     = bus_rdata;
    assign hready_out = req_valid ? bus_ready : 1'b1;
    assign hresp      = 1'b0;
endmodule
