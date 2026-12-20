// top_tb: testbench self-checking para hello_soc v2 + ahb_lite_bridge.
// Verifica: (1) UART TX/RX loopback de trama heartbeat 16B, (2) GPIO @ 0x1000,
// (3) AHB-Lite bridge en 0x4000_1000, (4) Watchdog arm/kick y timeout fail-closed.
`timescale 1ns/1ps
module top_tb_legacy;
    reg clk = 0;
    reg rst_n = 0;

    // AHB-Lite master stimulus
    reg        hsel = 0;
    reg [31:0] haddr = 0;
    reg [1:0]  htrans = 0;
    reg        hwrite = 0;
    reg [2:0]  hsize = 3'b010;
    reg [31:0] hwdata = 0;
    wire       hready_out;
    wire       hresp;
    wire [31:0] hrdata;

    // Bus interno
    wire        bus_valid, bus_we, bus_re, bus_ready;
    wire [17:0] bus_addr;
    wire [31:0] bus_wdata, bus_rdata;

    // Pines (loopback TX -> RX)
    wire       uart_line;
    wire [7:0] gpio;
    wire       kill_n;

    integer pass = 0;
    integer fail = 0;

    ahb_lite_bridge_108k u_bridge (
        .hclk(clk), .hresetn(rst_n),
        .hsel(hsel), .haddr(haddr), .htrans(htrans), .hwrite(hwrite),
        .hsize(hsize), .hwdata(hwdata), .hready_in(1'b1),
        .hready_out(hready_out), .hresp(hresp), .hrdata(hrdata),
        .bus_valid(bus_valid), .bus_we(bus_we), .bus_re(bus_re),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata),
        .bus_ready(bus_ready), .bus_rdata(bus_rdata)
    );

    hello_soc #(.CLK_DIV(8), .WDT_TIMEOUT(32'd200)) dut (
        .clk(clk), .rst_n(rst_n),
        .bus_valid(bus_valid), .bus_we(bus_we), .bus_re(bus_re),
        .bus_addr(bus_addr), .bus_wdata(bus_wdata),
        .bus_ready(bus_ready), .bus_rdata(bus_rdata),
        .uart_tx(uart_line), .uart_rx(uart_line),
        .gpio(gpio), .kill_n(kill_n)
    );

    always #10 clk = ~clk; // 50 MHz

    task ahb_write(input [31:0] addr, input [31:0] data);
        begin
            @(posedge clk);
            hsel   <= 1'b1;
            haddr  <= addr;
            htrans <= 2'b10; // NONSEQ
            hwrite <= 1'b1;
            @(posedge clk);
            hsel   <= 1'b0;
            htrans <= 2'b00;
            hwrite <= 1'b0;
            hwdata <= data;
            @(posedge clk);
        end
    endtask

    task ahb_read(input [31:0] addr, output [31:0] data);
        begin
            @(posedge clk);
            hsel   <= 1'b1;
            haddr  <= addr;
            htrans <= 2'b10;
            hwrite <= 1'b0;
            @(posedge clk);
            hsel   <= 1'b0;
            htrans <= 2'b00;
            #1;
            data = hrdata;
            @(posedge clk);
        end
    endtask

    reg [31:0] rd;
    reg [7:0]  hb [0:15];
    integer i, t;

    initial begin
        // Trama heartbeat de 16 bytes ("HO", ver=2, flags=1, tick=1, cmds=0, tag="OK!", xor)
        hb[0]=8'h48; hb[1]=8'h4F; hb[2]=8'h02; hb[3]=8'h01;
        hb[4]=8'h01; hb[5]=8'h00; hb[6]=8'h00; hb[7]=8'h00;
        hb[8]=8'h00; hb[9]=8'h00; hb[10]=8'h00; hb[11]=8'h00;
        hb[12]=8'h4F; hb[13]=8'h4B; hb[14]=8'h21;
        hb[15]=hb[0]^hb[1]^hb[2]^hb[3]^hb[4]^hb[5]^hb[6]^hb[7]^
               hb[8]^hb[9]^hb[10]^hb[11]^hb[12]^hb[13]^hb[14];

        #100 rst_n = 1;
        @(posedge clk);

        // 1) GPIO unificado @ 0x4000_1000 vía AHB-Lite bridge
        ahb_write(32'h4000_1000, 32'h0000_00AA);
        ahb_read(32'h4000_1000, rd);
        if (gpio === 8'hAA && rd[7:0] === 8'hAA) begin
            pass = pass + 1; $display("PASS: AHB GPIO @ 0x4000_1000");
        end else begin
            fail = fail + 1; $display("FAIL: AHB GPIO gpio=%h rd=%h", gpio, rd);
        end

        // 2) UART TX -> RX loopback de trama heartbeat completa de 16 bytes
        for (i = 0; i < 16; i = i + 1) begin
            ahb_write(32'h4000_0000, {24'h0, hb[i]});
            rd = 32'h0;
            for (t = 0; t < 200; t = t + 1) begin
                ahb_read(32'h4000_0004, rd);
                if (rd[1] == 1'b1 && rd[0] == 1'b0) t = 200;
            end
            ahb_read(32'h4000_0008, rd);
            if (rd[7:0] === hb[i]) begin
                pass = pass + 1;
            end else begin
                fail = fail + 1;
                $display("FAIL: UART loopback byte %0d exp=%h got=%h", i, hb[i], rd[7:0]);
            end
        end
        $display("INFO: 16-byte heartbeat loopback checked");

        // 3) Watchdog arm + kick mantiene kill_n=1
        ahb_write(32'h4000_2000, 32'h0000_005A); // arm
        repeat (80) @(posedge clk);
        ahb_write(32'h4000_2000, 32'h0000_00A5); // kick
        repeat (80) @(posedge clk);
        if (kill_n === 1'b1) begin
            pass = pass + 1; $display("PASS: WDT kick keeps kill_n=1");
        end else begin
            fail = fail + 1; $display("FAIL: WDT tripped early");
        end

        // 4) Watchdog timeout sin kick dispara contención fail-closed (kill_n=0)
        repeat (220) @(posedge clk);
        ahb_read(32'h4000_2004, rd);
        if (kill_n === 1'b0 && rd[1] === 1'b1) begin
            pass = pass + 1; $display("PASS: WDT timeout fail-closed kill_n=0");
        end else begin
            fail = fail + 1; $display("FAIL: WDT timeout kill_n=%b st=%h", kill_n, rd);
        end

        $display("RESULT pass=%0d fail=%0d", pass, fail);
        $finish;
    end

    initial begin
        #2000000;
        $display("FAIL: global timeout");
        $finish;
    end
endmodule
