// uart_rx: receptor serie 8N1 sintetizable con sincronizador 2-FF.
// rx_valid se mantiene en alto hasta que la CPU lee UART_RXDATA (rx_read=1).
module uart_rx #(parameter CLK_DIV = 434) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    input  wire       rx_read,
    output reg  [7:0] rx_data,
    output reg        rx_valid
);
    localparam IDLE  = 2'd0,
               START = 2'd1,
               DATA  = 2'd2,
               STOP  = 2'd3;

    reg        rx_sync0, rx_sync1;
    reg [1:0]  state;
    reg [15:0] clk_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync0 <= 1'b1;
            rx_sync1 <= 1'b1;
        end else begin
            rx_sync0 <= rx;
            rx_sync1 <= rx_sync0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= IDLE;
            clk_cnt  <= 16'd0;
            bit_idx  <= 3'd0;
            shift    <= 8'd0;
            rx_data  <= 8'd0;
            rx_valid <= 1'b0;
        end else begin
            if (rx_read) begin
                rx_valid <= 1'b0;
            end

            case (state)
                IDLE: begin
                    if (rx_sync1 == 1'b0) begin
                        clk_cnt <= 16'd0;
                        state   <= START;
                    end
                end
                START: begin
                    if (clk_cnt == (CLK_DIV >> 1)) begin
                        if (rx_sync1 == 1'b0) begin
                            clk_cnt <= 16'd0;
                            bit_idx <= 3'd0;
                            state   <= DATA;
                        end else begin
                            state <= IDLE; // glitch en start bit
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end
                DATA: begin
                    if (clk_cnt == CLK_DIV - 1) begin
                        clk_cnt        <= 16'd0;
                        shift[bit_idx] <= rx_sync1;
                        if (bit_idx == 3'd7) begin
                            state <= STOP;
                        end else begin
                            bit_idx <= bit_idx + 3'd1;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end
                STOP: begin
                    if (clk_cnt == CLK_DIV - 1) begin
                        clk_cnt <= 16'd0;
                        if (rx_sync1 == 1'b1) begin
                            rx_data  <= shift;
                            rx_valid <= 1'b1;
                        end
                        state <= IDLE;
                    end else begin
                        clk_cnt <= clk_cnt + 16'd1;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
