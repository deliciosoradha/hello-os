`timescale 1ns/1ps
`ifndef URAM_TS_SLOTS
`define URAM_TS_SLOTS 64
`endif
// top_tb.v — Testbench unificado AHB-Lite 32-bit para hello_soc v3 (UART + GPIO + WDT + URAM-GPU)
module top_tb;
    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    always #5 clk = ~clk; // 100 MHz

    // AHB-Lite master signals
    reg         hsel      = 1'b0;
    reg  [31:0] haddr     = 32'd0;
    reg  [1:0]  htrans    = 2'b00;
    reg         hwrite    = 1'b0;
    reg  [2:0]  hsize     = 3'b010; // 32-bit word
    reg  [31:0] hwdata    = 32'd0;
    wire        hready_out;
    wire        hresp;
    wire [31:0] hrdata;

    // Bus interno 32-bit
    wire        bus_valid, bus_we, bus_re, bus_ready;
    wire [17:0] bus_addr;
    wire [31:0] bus_wdata, bus_rdata;

    // Pines externos
    wire        uart_tx;
    reg         uart_rx = 1'b1;
    wire [7:0]  gpio;
    wire        kill_n;
    wire        gpu_busy, gpu_done;

    ahb_lite_bridge_108k u_bridge (
        .hclk       (clk),
        .hresetn    (rst_n),
        .hsel       (hsel),
        .haddr      (haddr),
        .htrans     (htrans),
        .hwrite     (hwrite),
        .hsize      (hsize),
        .hwdata     (hwdata),
        .hready_in  (hready_out),
        .hready_out (hready_out),
        .hresp      (hresp),
        .hrdata     (hrdata),
        .bus_valid  (bus_valid),
        .bus_we     (bus_we),
        .bus_re     (bus_re),
        .bus_addr   (bus_addr),
        .bus_wdata  (bus_wdata),
        .bus_ready  (bus_ready),
        .bus_rdata  (bus_rdata)
    );

    hello_soc #(
        .CLK_DIV     (8),
        .WDT_TIMEOUT (32'd400)
    ) u_soc (
        .clk       (clk),
        .rst_n     (rst_n),
        .bus_valid (bus_valid),
        .bus_we    (bus_we),
        .bus_re    (bus_re),
        .bus_addr  (bus_addr),
        .bus_wdata (bus_wdata),
        .bus_ready (bus_ready),
        .bus_rdata (bus_rdata),
        .uart_tx   (uart_tx),
        .uart_rx   (uart_rx),
        .gpio      (gpio),
        .kill_n    (kill_n),
        .gpu_busy  (gpu_busy),
        .gpu_done  (gpu_done)
    );

    integer pass_cnt = 0;
    integer fail_cnt = 0;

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

    // Transacción AHB-Lite de escritura 32-bit con soporte de wait states
    task ahb_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            @(negedge clk);
            hsel   = 1'b1;
            haddr  = addr;
            htrans = 2'b10; // NONSEQ
            hwrite = 1'b1;
            @(posedge clk);
            while (!hready_out) @(posedge clk);
            // Data phase
            @(negedge clk);
            hsel   = 1'b0;
            htrans = 2'b00;
            hwrite = 1'b0;
            hwdata = data;
            @(posedge clk);
            while (!hready_out) @(posedge clk);
        end
    endtask

    // Transacción AHB-Lite de lectura 32-bit con soporte de wait states
    task ahb_read;
        input  [31:0] addr;
        output [31:0] data;
        begin
            @(negedge clk);
            hsel   = 1'b1;
            haddr  = addr;
            htrans = 2'b10; // NONSEQ
            hwrite = 1'b0;
            @(posedge clk);
            while (!hready_out) @(posedge clk);
            // Data phase
            @(negedge clk);
            hsel   = 1'b0;
            htrans = 2'b00;
            @(posedge clk);
            while (!hready_out) @(posedge clk);
            data = hrdata;
        end
    endtask

    reg [31:0] rd;
    reg [31:0] cyc;
    integer guard;
    localparam [31:0] TS_LAST_ADDR = 32'h4002_0000 + (`URAM_TS_SLOTS * 16 * 27 * 4) - 4;

    initial begin
        rst_n = 1'b0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        // 1. GPIO & Watchdog arm/kick
        ahb_write(32'h4000_1000, 32'h0000_0003);
        ahb_read (32'h4000_1000, rd);
        check_eq("GPIO_OUT_RW", rd, 32'h0000_0003);

        ahb_write(32'h4000_2000, 32'h0000_005A); // arm
        ahb_read (32'h4000_2004, rd);
        check_eq("WDT_ARMED", rd, 32'h0000_0001);
        check_eq("KILL_N_HIGH", {31'd0, kill_n}, 32'd1);

        // 2. URAM 32-bit zero-copy load (Tensor A en [0..3], Tensor B en [32..35])
        ahb_write(32'h4000_4000, 32'h0000_0000); // swizzle_en = 0
        ahb_write(32'h4000_3000, 32'h0002_0001); // A[0]=(1,2)
        ahb_write(32'h4000_3004, 32'h0004_0003); // A[1]=(3,4)
        ahb_write(32'h4000_3008, 32'h0006_0005); // A[2]=(5,6)
        ahb_write(32'h4000_300C, 32'h0008_0007); // A[3]=(7,8)

        ahb_write(32'h4000_3080, 32'h0002_000A); // B[0]=(10,2)
        ahb_write(32'h4000_3084, 32'h0002_000A); // B[1]=(10,2)
        ahb_write(32'h4000_3088, 32'h0002_000A); // B[2]=(10,2)
        ahb_write(32'h4000_308C, 32'h0002_000A); // B[3]=(10,2)

        // Verifica lectura 32-bit directa de URAM con wait state
        ahb_read (32'h4000_300C, rd);
        check_eq("URAM_LINEAR_RD", rd, 32'h0008_0007);

        // 3. Lanzamiento GPU SIMD zero-copy: vec_len=4, base_out=64, base_b=32, base_a=0
        ahb_write(32'h4000_4004, 32'h0440_2000);
        ahb_write(32'h4000_4000, 32'h0000_0001); // start=1

        guard = 0;
        rd = 32'd0;
        while ((rd[1] == 1'b0) && (guard < 200)) begin
            ahb_read(32'h4000_4000, rd);
            guard = guard + 1;
        end
        check_eq("GPU_DONE_FLAG", {31'd0, rd[1]}, 32'd1);

        ahb_read(32'h4000_4008, rd);
        check_eq("GPU_ACC_EXACT", rd, 32'd200);

        ahb_read(32'h4000_3100, rd); // URAM[64] = 0x4000_3000 + 64*4 = 0x4000_3100
        check_eq("URAM_ZEROCOPY_OUT", rd, 32'd200);

        ahb_read(32'h4000_400C, cyc);
        $display("[INFO] GPU_CYCLES = %0d", cyc);

        // 4. ALU configurable: ADD (01), SUB (10), MUL (11)
        ahb_write(32'h4000_4004, 32'h0460_2000); // len=4, out=96, B=32, A=0
        ahb_write(32'h4000_4000, 32'h0000_0009); // op=ADD + start
        guard = 0; rd = 0;
        while ((rd[1] == 1'b0) && (guard < 300)) begin ahb_read(32'h4000_4000, rd); guard = guard + 1; end
        ahb_read(32'h4000_4008, rd);
        check_eq("GPU_ADD_ACC", rd, 32'd84);
        ahb_read(32'h4000_3180, rd);
        check_eq("GPU_ADD_FIRST", rd, 32'h0004_000B);
        ahb_read(32'h4000_318C, rd);
        check_eq("GPU_ADD_LAST", rd, 32'h000A_0011);

        ahb_write(32'h4000_4000, 32'h0000_0011); // op=SUB + start
        guard = 0; rd = 0;
        while ((rd[1] == 1'b0) && (guard < 300)) begin ahb_read(32'h4000_4000, rd); guard = guard + 1; end
        ahb_read(32'h4000_4008, rd);
        check_eq("GPU_SUB_ACC", rd, 32'hFFFF_FFF4);
        ahb_read(32'h4000_3180, rd);
        check_eq("GPU_SUB_FIRST", rd, 32'h0000_FFF7);
        ahb_read(32'h4000_318C, rd);
        check_eq("GPU_SUB_LAST", rd, 32'h0006_FFFD);

        ahb_write(32'h4000_4000, 32'h0000_0019); // op=MUL + start
        guard = 0; rd = 0;
        while ((rd[1] == 1'b0) && (guard < 300)) begin ahb_read(32'h4000_4000, rd); guard = guard + 1; end
        ahb_read(32'h4000_4008, rd);
        check_eq("GPU_MUL_ACC", rd, 32'd200);
        ahb_read(32'h4000_3180, rd);
        check_eq("GPU_MUL_FIRST", rd, 32'h0004_000A);
        ahb_read(32'h4000_318C, rd);
        check_eq("GPU_MUL_LAST", rd, 32'h0010_0046);

        // 5. URAM Treeseracto 108 KiB: primer y último acceso exacto
        ahb_write(32'h4002_0000, 32'h1080_0001);
        ahb_write(TS_LAST_ADDR, 32'h1080_F0FF);
        ahb_read (32'h4002_0000, rd);
        check_eq("TS_FIRST_WORD", rd, 32'h1080_0001);
        ahb_read (TS_LAST_ADDR, rd);
        check_eq("TS_LAST_WORD", rd, 32'h1080_F0FF);

        // 6. Hilbert-2D Swizzle roundtrip (swizzle_en=1)
        ahb_write(32'h4000_4000, 32'h0000_0002); // swizzle_en = 1
        ahb_write(32'h4000_3234, 32'hCAFE_BABE); // (y,x) swizzled
        ahb_read (32'h4000_3234, rd);
        check_eq("URAM_HILBERT_RW", rd, 32'hCAFE_BABE);

        // 7. Watchdog fail-closed (0xFF -> kill_n=0 bloquea futuros lanzamientos GPU)
        ahb_write(32'h4000_2000, 32'h0000_00FF);
        repeat (2) @(posedge clk);
        check_eq("WDT_KILL_N_LOW", {31'd0, kill_n}, 32'd0);

        ahb_write(32'h4000_4000, 32'h0000_0001); // intento de start bloqueado por kill_n=0
        repeat (4) @(posedge clk);
        check_eq("GPU_BLOCKED_ON_KILL", {31'd0, gpu_busy}, 32'd0);

        $display("RESULT pass=%0d fail=%0d", pass_cnt, fail_cnt);
        if (fail_cnt != 0) $fatal(1, "FAIL");
        $finish;
    end
endmodule
