// key_expansion.v
// Expands the 128 bit cipher key into 11 round keys, one per clock.
//
// This used to compute all 44 words combinationally, which made it the critical
// path - about 40 logic levels, WNS -15.645 ns against a 10 ns clock, 805 failing
// endpoints. Restructured to reuse a single g/rcon_rom pair indexed by
// round_counter, with curr_w0..w3 fed back each cycle. Costs ~11 extra cycles per
// key load and closes timing at the full 100 MHz.
//
// Because of that, round_key is not valid right after load. key_ready goes high
// when the expansion finishes, and aes128_core waits on it in WAIT_KEY before
// starting INIT_ROUND.

module key_expansion (
    input  wire        clk,
    input  wire        rst_n,
    input  wire         load,
    input  wire [127:0] cipher_key,
    input  wire  [3:0]  round_index,
    output wire [127:0] round_key,
    output reg          key_ready
);

    reg [2:0] state, nstate;
    reg [3:0] round_counter;
    reg [31:0] curr_w0, curr_w1, curr_w2, curr_w3;

    reg [127:0] round_keys [0:10];
    integer i;

    localparam [2:0] IDLE    = 3'd0;
    localparam [2:0] LOAD    = 3'd1;
    localparam [2:0] COMPUTE = 3'd2;
    localparam [2:0] DONE    = 3'd3;

    wire [7:0]  rcon_byte;
    wire [31:0] g_out;
    rcon_rom rcon_inst (.round_index(round_counter), .o_rcon_byte(rcon_byte));
    g        g_inst    (.i_data(curr_w3), .rcon_byte(rcon_byte), .o_data(g_out));

    wire [31:0] new_w0 = curr_w0 ^ g_out;
    wire [31:0] new_w1 = new_w0  ^ curr_w1;
    wire [31:0] new_w2 = new_w1  ^ curr_w2;
    wire [31:0] new_w3 = new_w2  ^ curr_w3;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= IDLE;
        else        state <= nstate;
    end

    always @(*) begin
        nstate = state;
        case (state)
            IDLE: begin
                if (load)
                nstate = LOAD;
                else
                nstate = IDLE;
            end
            LOAD: begin
                nstate = COMPUTE;
            end
            COMPUTE: begin
                if(round_counter == 4'd10)
                nstate = DONE;
                else
                nstate = COMPUTE;
            end
            DONE: begin
                nstate = IDLE;
            end
            default: nstate = IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            round_counter <= 4'd0;
            curr_w0 <= 32'd0;
            curr_w1 <= 32'd0;
            curr_w2 <= 32'd0;
            curr_w3 <= 32'd0;
            key_ready <= 1'b0;
            for (i = 0; i <= 10; i = i + 1)
                round_keys[i] <= 128'd0;
        end else begin
            case (state)
                IDLE: begin
                    round_counter <= 4'd0;
                    if(load && round_counter == 4'd0) begin
                        round_keys[0] <= cipher_key;
                        key_ready <= 'd0;
                    end
                end
                LOAD: begin
                    round_counter <= round_counter + 1'd1;
                    curr_w0 <= cipher_key[127:96];
                    curr_w1 <= cipher_key[95:64];
                    curr_w2 <= cipher_key[63:32];
                    curr_w3 <= cipher_key[31:0];
                    key_ready <= 1'b0;
                end
                COMPUTE: begin
                    round_keys[round_counter] <= {new_w0, new_w1, new_w2, new_w3};
                    curr_w0 <= new_w0;
                    curr_w1 <= new_w1;
                    curr_w2 <= new_w2;
                    curr_w3 <= new_w3;
                    round_counter <= round_counter + 1'd1;
                end
                DONE: begin
                    key_ready <= 1'b1;
                end
                default: ;
            endcase
        end
    end

    assign round_key = round_keys[round_index];

endmodule
