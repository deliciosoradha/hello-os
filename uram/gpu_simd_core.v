// gpu_simd_core.v — SIMD 2xINT16 packed 32-bit, zero-copy y ALU configurable.
// op_mode: 00=DOT (acumulado único), 01=ADD vectorial, 10=SUB vectorial, 11=MUL vectorial.
// DOT conserva el camino rápido original; ADD/SUB/MUL escriben base_out+idx y también acumulan.
module gpu_simd_core (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        cmd_start,
    input  wire [7:0]  base_a,
    input  wire [7:0]  base_b,
    input  wire [7:0]  base_out,
    input  wire [7:0]  vec_len,
    input  wire [1:0]  op_mode,
    output reg         busy,
    output reg         done,
    output reg  [31:0] acc_out,
    output reg  [15:0] perf_cycles,
    output reg         gpu_en,
    output reg         gpu_we,
    output reg  [7:0]  gpu_addr,
    output reg  [31:0] gpu_wdata,
    input  wire [31:0] gpu_rdata
);
    localparam S_IDLE   = 3'd0,
               S_CAP_A  = 3'd1,
               S_RD_B   = 3'd2,
               S_MAC    = 3'd3,
               S_WR_OUT = 3'd4,
               S_NEXT   = 3'd5;

    reg [2:0]  state;
    reg [7:0]  idx;
    reg [1:0]  active_op;
    reg [31:0] reg_a;

    wire signed [15:0] a0 = reg_a[15:0];
    wire signed [15:0] a1 = reg_a[31:16];
    wire signed [15:0] b0 = gpu_rdata[15:0];
    wire signed [15:0] b1 = gpu_rdata[31:16];

    // Resultados con semántica INT16 por carril; el acumulador se extiende con signo.
    wire signed [15:0] add0 = a0 + b0;
    wire signed [15:0] add1 = a1 + b1;
    wire signed [15:0] sub0 = a0 - b0;
    wire signed [15:0] sub1 = a1 - b1;
    wire signed [31:0] p0 = a0 * b0;
    wire signed [31:0] p1 = a1 * b1;

    wire signed [31:0] add_acc = {{16{add0[15]}}, add0} + {{16{add1[15]}}, add1};
    wire signed [31:0] sub_acc = {{16{sub0[15]}}, sub0} + {{16{sub1[15]}}, sub1};
    wire signed [31:0] mul_acc = p0 + p1;

    wire signed [31:0] step_acc = (active_op == 2'd1) ? add_acc :
                                  (active_op == 2'd2) ? sub_acc : mul_acc;
    wire [31:0] element_result = (active_op == 2'd1) ? {add1, add0} :
                                 (active_op == 2'd2) ? {sub1, sub0} :
                                 {p1[15:0], p0[15:0]};
    wire last_element = (idx + 8'd1 >= vec_len);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= S_IDLE;
            idx         <= 8'd0;
            active_op   <= 2'd0;
            reg_a       <= 32'd0;
            acc_out     <= 32'd0;
            perf_cycles <= 16'd0;
            busy        <= 1'b0;
            done        <= 1'b0;
            gpu_en      <= 1'b0;
            gpu_we      <= 1'b0;
            gpu_addr    <= 8'd0;
            gpu_wdata   <= 32'd0;
        end else begin
            gpu_en <= 1'b0;
            gpu_we <= 1'b0;

            if (busy) begin
                perf_cycles <= perf_cycles + 16'd1;
            end

            case (state)
                S_IDLE: begin
                    if (cmd_start && vec_len != 8'd0) begin
                        idx         <= 8'd0;
                        active_op   <= op_mode;
                        acc_out     <= 32'd0;
                        perf_cycles <= 16'd0;
                        busy        <= 1'b1;
                        done        <= 1'b0;
                        gpu_en      <= 1'b1;
                        gpu_we      <= 1'b0;
                        gpu_addr    <= base_a;
                        state       <= S_CAP_A;
                    end
                end
                S_CAP_A: begin
                    gpu_en   <= 1'b1;
                    gpu_we   <= 1'b0;
                    gpu_addr <= base_b + idx;
                    state    <= S_RD_B;
                end
                S_RD_B: begin
                    reg_a <= gpu_rdata;
                    state <= S_MAC;
                end
                S_MAC: begin
                    acc_out <= acc_out + step_acc;
                    // DOT no escribe por elemento: conserva el camino rápido original.
                    if ((active_op == 2'd0) && !last_element) begin
                        idx      <= idx + 8'd1;
                        gpu_en   <= 1'b1;
                        gpu_we   <= 1'b0;
                        gpu_addr <= base_a + idx + 8'd1;
                        state    <= S_CAP_A;
                    end else begin
                        state <= S_WR_OUT;
                    end
                end
                S_WR_OUT: begin
                    gpu_en    <= 1'b1;
                    gpu_we    <= 1'b1;
                    gpu_addr  <= (active_op == 2'd0) ? base_out : base_out + idx;
                    gpu_wdata <= (active_op == 2'd0) ? acc_out : element_result;
                    if (last_element) begin
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        state <= S_IDLE;
                    end else begin
                        state <= S_NEXT;
                    end
                end
                S_NEXT: begin
                    // La escritura anterior ya quedó comprometida; ahora se solicita el siguiente A.
                    idx      <= idx + 8'd1;
                    gpu_en   <= 1'b1;
                    gpu_we   <= 1'b0;
                    gpu_addr <= base_a + idx + 8'd1;
                    state    <= S_CAP_A;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
