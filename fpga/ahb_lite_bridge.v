// ahb_lite_bridge.v — Puente esclavo AHB-Lite 32-bit (ARM Cortex-M1/M0+/M3/M4)
// hacia el bus de periféricos de hello_soc v3 (UART/GPIO/WDT + URAM + GPU).
// Decodifica 0x4000_0000..0x4000_FFFF -> bus_addr[15:0] con soporte de wait states (bus_ready).
module ahb_lite_bridge (
    input  wire        hclk,
    input  wire        hresetn,
    // Lado maestro AHB-Lite (CPU ARM Cortex-M)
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
    // Lado periféricos 32-bit (hello_soc v3)
    output wire        bus_valid,
    output wire        bus_we,
    output wire        bus_re,
    output wire [15:0] bus_addr,
    output wire [31:0] bus_wdata,
    input  wire        bus_ready,
    input  wire [31:0] bus_rdata
);
    reg        req_valid;
    reg        req_write;
    reg [15:0] req_addr;

    wire ahb_transfer  = hsel && hready_in && htrans[1]; // NONSEQ (2'b10) o SEQ (2'b11)
    wire addr_in_range = (haddr[31:16] == 16'h4000);

    always @(posedge hclk or negedge hresetn) begin
        if (!hresetn) begin
            req_valid <= 1'b0;
            req_write <= 1'b0;
            req_addr  <= 16'h0000;
        end else if (hready_in) begin
            req_valid <= ahb_transfer && addr_in_range;
            req_write <= hwrite;
            req_addr  <= haddr[15:0];
        end
    end

    assign bus_valid  = req_valid;
    assign bus_we     = req_valid && req_write;
    assign bus_re     = req_valid && !req_write;
    assign bus_addr   = req_addr;
    assign bus_wdata  = hwdata;

    assign hrdata     = bus_rdata;
    assign hready_out = req_valid ? bus_ready : 1'b1;
    assign hresp      = 1'b0; // OKAY
endmodule
