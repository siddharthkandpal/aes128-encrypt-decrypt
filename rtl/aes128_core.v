// aes128_core.v
// Round FSM + datapath. Ties together sbox/inv_sbox, shift_rows/
// inv_shift_rows, mix_columns/inv_mix_columns, add_round_key, and
// key_expansion into a full 10-round AES-128 encrypt/decrypt.
//
// See docs/architecture.md Section 4 for the FSM state diagram and Section
// 5 for the encrypt-vs-decrypt nuance (round key order reverses; inverse
// transforms are genuinely different circuits, not the forward ones run
// backwards). Section 4 also calls out the straight-inverse-cipher vs.
// equivalent-inverse-cipher decision for the decrypt path — make that
// decision before writing this module and record it here:
//
//   Chosen decrypt structure: ___________________________
//
// Suggested state encoding (adjust as needed):
//   IDLE -> LOAD -> INIT_ROUND -> ROUND (counter 1..9) -> FINAL_ROUND -> DONE

module aes128_core (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,
    input  wire         decrypt,      // 0 = encrypt, 1 = decrypt
    input  wire [127:0] key_in,
    input  wire [127:0] data_in,      // plaintext (encrypt) or ciphertext (decrypt)
    output wire [127:0] data_out,     // ciphertext (encrypt) or plaintext (decrypt)
    output wire         done
);
    localparam IDLE = 4'd0;
    localparam LOAD = 4'd1;
    localparam INIT_ROUND = 4'd2;
    localparam ROUND = 4'd3;
    localparam FINAL_ROUND = 4'd4;
    localparam DONE = 4'd5;


    //wire decalrations
    wire round0_done;


    //reg declartations
    reg [3:0] state, nstate;
    reg [3:0] round_index; // 0..10, incremented every round (including INIT_ROUND and FINAL_ROUND)
    reg load; // load to pass to key_expansion.v, load new cipher key on this pulse

    //assign statements
    assign round0_done = (state == INIT_ROUND) ? 1'b1 : 1'b0; //round 0 is done when we are in the INIT_ROUND state
    // ------------------------------------------------------------------
    // State register: holds "the state as of right now." Every stage
    // (SubBytes, ShiftRows, MixColumns, AddRoundKey) reads from this and,
    // when it's its turn, writes back into it on the next clock edge.
    // This register is what makes reusing one add_round_key instance
    // across 11 cycles possible -- see the Option A discussion.
    // ------------------------------------------------------------------
    reg  [127:0] state_reg;

    // TODO: round_key must come from key_expansion.v, indexed by your
    // round counter. Placeholder wire until key_expansion is wired in.
    wire [127:0] current_round_key;

    // ------------------------------------------------------------------
    // add_round_key: ONE instance, reused across all 11 uses (Option A).
    // Its inputs are wired to state_reg / current_round_key, which the
    // FSM below changes every cycle -- the module itself never changes.
    // ------------------------------------------------------------------
    wire [127:0] ark_result;

    add_round_key ark_inst (
        .state_in  (state_reg),
        .round_key (current_round_key),
        .state_out (ark_result)
    );

    always@(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 'd0;
            nstate <= 'd0;
        end
        else begin
            state <= nstate;
        end 
    end

    //State transition logic
    always@(*) begin
        case(state)
            IDLE: begin
                if(start) begin
                    nstate = LOAD;
                end
                else begin
                    nstate = IDLE;
                end
            end
            LOAD: begin
                nstate = INIT_ROUND;
            end
            INIT_ROUND: begin
                if (round0_done) 
                    nstate = ROUNDS;
                else nstate = INIT_ROUND; 
            end
            ROUNDS: begin
                if (round_index == 'd10) 
                    nstate = FINAL_ROUND;
                else nstate = ROUNDS;
            end
            FINAL_ROUND: begin
                nstate = DONE;
            end
            DONE: begin
                nstate = IDLE;
            end
            default: begin
                nstate = IDLE;
            end
        endcase
    end


always@(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            round_index <= 'd0;
            load <= 'd0;
        end
        else begin
            case(sy)


endmodule
