// aes128_core.v
// Round FSM + datapath. Ties together sbox/inv_sbox, shift_rows/
// inv_shift_rows, mix_columns/inv_mix_columns, add_round_key, and
// key_expansion into a full 10-round AES-128 encrypt/decrypt.
//
// See docs/architecture.md Section 4 for the FSM state diagram and Section
// 5 for the encrypt-vs-decrypt nuance (round key order reverses; inverse
// transforms are genuinely different circuits, not the forward ones run
// backwards).
//
//   Chosen decrypt structure: EQUIVALENT INVERSE CIPHER (FIPS-197 sec 5.3.5)
//
// Consequences of that choice, all derived in docs/decrypt_design.md:
//   - Round body is InvSubBytes -> InvShiftRows -> InvMixColumns ->
//     AddRoundKey, i.e. the same shape as the encrypt round, so both
//     directions share one datapath with per-stage forward/inverse muxes.
//   - inv_mix_columns is instantiated TWICE: once on the state path, once on
//     the key path. That falls straight out of the linearity identity
//     IMC(S ^ K) = IMC(S) ^ IMC(K) -- two applications, two operands, both
//     needed in the same cycle.
//   - Round keys 1..9 are used as IMC(K_i); keys K_10 and K_0 are used raw,
//     since they sit outside the round loop. Hence the round_key_for_ark
//     mux condition (decrypt && round_index != 0 && round_index != 10).
//   - key_expansion.v is unchanged and direction-agnostic; decrypt just reads
//     round_keys[] in the opposite order (10 -> 0).
//
// State encoding:
//   IDLE -> LOAD -> WAIT_KEY -> INIT_ROUND -> ROUNDS (x9) -> FINAL_ROUND -> DONE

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
    localparam WAIT_KEY = 4'd2;
    localparam INIT_ROUND = 4'd3;
    localparam ROUNDS = 4'd4;
    localparam FINAL_ROUND = 4'd5;
    localparam DONE = 4'd6;

    // ------------------------------------------------------------------
    // All signal declarations up front, before anything below references
    // them. Vivado synthesis auto-creates an implicit 1-bit net the first
    // time it sees an undeclared identifier used -- so state_reg (128
    // bits) or state (a case selector) referenced ahead of their real
    // declarations were at risk of silently truncating to 1 bit in the
    // real netlist while simulating fine in iverilog (full elaboration
    // pass). See Vivado warning Synth 8-6901 / bring_up_journal.md.
    // ------------------------------------------------------------------
    wire round0_done;
    wire key_ready;

    reg [3:0] state, nstate;
    reg [3:0] round_index; // 0..10, incremented every round (including INIT_ROUND and FINAL_ROUND)
    reg load; // load to pass to key_expansion.v, load new cipher key on this pulse

    // ------------------------------------------------------------------
    // State register: holds "the state as of right now." Every stage
    // (SubBytes, ShiftRows, MixColumns, AddRoundKey) reads from this and,
    // when it's its turn, writes back into it on the next clock edge.
    // This register is what makes reusing one add_round_key instance
    // across 11 cycles possible -- see the Option A discussion.
    // ------------------------------------------------------------------
    reg  [127:0] state_reg;

    wire [127:0] current_round_key;
    wire [127:0] mix_columns_result;
    wire [127:0] shift_rows_result;
    wire [127:0] round_key_xor_in;
    wire [127:0] ark_result;

    wire [7:0] sub0, sub1, sub2, sub3, sub4, sub5, sub6, sub7;
    wire [7:0] sub8, sub9, sub10, sub11, sub12, sub13, sub14, sub15;
    wire [127:0] subbytes_result;

    wire [7:0] isub0, isub1, isub2, isub3, isub4, isub5, isub6, isub7;
    wire [7:0] isub8, isub9, isub10, isub11, isub12, isub13, isub14, isub15;
    wire [127:0] inv_subbytes_result;
    wire [127:0] inv_shift_rows_result;
    wire [127:0] inv_mix_columns_result;

    wire [127:0] decrypted_round_key;  // current_round_key run through inv_mix_columns,
                                        // used only for the middle decrypt rounds (1..9)
    wire [127:0] round_key_for_ark;    // what add_round_key actually uses this cycle --
                                        // current_round_key as-is, or decrypted_round_key,
                                        // depending on decrypt and which round we're in

    // data_out just reflects state_reg continuously; it only matters once
    // done is high (state_reg holds the final ciphertext throughout DONE,
    // since nothing overwrites it in the DONE case branch below).
    assign data_out = state_reg;
    assign done = (state == DONE);

    //assign statements
    assign round0_done = (state == INIT_ROUND) ? 1'b1 : 1'b0; //round 0 is done when we are in the INIT_ROUND state

    // ------------------------------------------------------------------
    // add_round_key: ONE instance, reused across all 11 uses (Option A).
    // Its inputs are wired to state_reg / current_round_key, which the
    // FSM below changes every cycle -- the module itself never changes.
    // ------------------------------------------------------------------
    add_round_key ark_inst (
        .state_in  (round_key_xor_in),
        .round_key (round_key_for_ark),
        .state_out (ark_result)
    );

    key_expansion key_expansion_inst (
        .clk         (clk),
        .rst_n       (rst_n),
        .load        (load),
        .cipher_key  (key_in),
        .round_index (round_index),
        .round_key   (current_round_key),
        .key_ready   (key_ready)
    );

    // ------------------------------------------------------------------
    // SubBytes: 16 sbox instances, one per byte of state_reg. Byte
    // numbering matches the convention already used in shift_rows.v
    // (byte0 = MSB state_reg[127:120] ... byte15 = LSB state_reg[7:0]).
    // SubBytes is a pure substitution -- it doesn't move bytes around --
    // so sub0..sub15 reassemble in the same order they came in.
    // ------------------------------------------------------------------
    sbox sbox_inst0  (.in_byte(state_reg[127:120]), .out_byte(sub0));
    sbox sbox_inst1  (.in_byte(state_reg[119:112]), .out_byte(sub1));
    sbox sbox_inst2  (.in_byte(state_reg[111:104]), .out_byte(sub2));
    sbox sbox_inst3  (.in_byte(state_reg[103:96]),  .out_byte(sub3));
    sbox sbox_inst4  (.in_byte(state_reg[95:88]),   .out_byte(sub4));
    sbox sbox_inst5  (.in_byte(state_reg[87:80]),   .out_byte(sub5));
    sbox sbox_inst6  (.in_byte(state_reg[79:72]),   .out_byte(sub6));
    sbox sbox_inst7  (.in_byte(state_reg[71:64]),   .out_byte(sub7));
    sbox sbox_inst8  (.in_byte(state_reg[63:56]),   .out_byte(sub8));
    sbox sbox_inst9  (.in_byte(state_reg[55:48]),   .out_byte(sub9));
    sbox sbox_inst10 (.in_byte(state_reg[47:40]),   .out_byte(sub10));
    sbox sbox_inst11 (.in_byte(state_reg[39:32]),   .out_byte(sub11));
    sbox sbox_inst12 (.in_byte(state_reg[31:24]),   .out_byte(sub12));
    sbox sbox_inst13 (.in_byte(state_reg[23:16]),   .out_byte(sub13));
    sbox sbox_inst14 (.in_byte(state_reg[15:8]),    .out_byte(sub14));
    sbox sbox_inst15 (.in_byte(state_reg[7:0]),     .out_byte(sub15));


    inv_sbox inv_sbox_inst0  (.in_byte(state_reg[127:120]), .out_byte(isub0));
    inv_sbox inv_sbox_inst1  (.in_byte(state_reg[119:112]), .out_byte(isub1));
    inv_sbox inv_sbox_inst2  (.in_byte(state_reg[111:104]), .out_byte(isub2));
    inv_sbox inv_sbox_inst3  (.in_byte(state_reg[103:96]),  .out_byte(isub3));
    inv_sbox inv_sbox_inst4  (.in_byte(state_reg[95:88]),   .out_byte(isub4));
    inv_sbox inv_sbox_inst5  (.in_byte(state_reg[87:80]),   .out_byte(isub5));
    inv_sbox inv_sbox_inst6  (.in_byte(state_reg[79:72]),   .out_byte(isub6));
    inv_sbox inv_sbox_inst7  (.in_byte(state_reg[71:64]),   .out_byte(isub7));
    inv_sbox inv_sbox_inst8  (.in_byte(state_reg[63:56]),   .out_byte(isub8));
    inv_sbox inv_sbox_inst9  (.in_byte(state_reg[55:48]),   .out_byte(isub9));
    inv_sbox inv_sbox_inst10 (.in_byte(state_reg[47:40]),   .out_byte(isub10));
    inv_sbox inv_sbox_inst11 (.in_byte(state_reg[39:32]),   .out_byte(isub11));
    inv_sbox inv_sbox_inst12 (.in_byte(state_reg[31:24]),   .out_byte(isub12));
    inv_sbox inv_sbox_inst13 (.in_byte(state_reg[23:16]),   .out_byte(isub13));
    inv_sbox inv_sbox_inst14 (.in_byte(state_reg[15:8]),    .out_byte(isub14));
    inv_sbox inv_sbox_inst15 (.in_byte(state_reg[7:0]),     .out_byte(isub15)); 


    assign subbytes_result = {sub0, sub1, sub2, sub3, sub4, sub5, sub6, sub7,
                               sub8, sub9, sub10, sub11, sub12, sub13, sub14, sub15};

    assign inv_subbytes_result = {isub0, isub1, isub2,  isub3,  isub4,  isub5,  isub6,  isub7,
                                   isub8, isub9, isub10, isub11, isub12, isub13, isub14, isub15};

    // ------------------------------------------------------------------
    // ShiftRows: takes SubBytes' output, reorders bytes.
    // ------------------------------------------------------------------
    shift_rows shift_rows_inst (
        .state_in  (subbytes_result),
        .state_out (shift_rows_result)
    );

    inv_shift_rows inv_shift_rows_inst (
        .state_in  (inv_subbytes_result),
        .state_out (inv_shift_rows_result)
    );

    // ------------------------------------------------------------------
    // MixColumns: takes ShiftRows' output. Not used in FINAL_ROUND --
    // the mux above already routes shift_rows_result straight to
    // add_round_key for that state, bypassing this.
    // ------------------------------------------------------------------
    mix_columns mix_columns_inst (
        .state_in  (shift_rows_result),
        .state_out (mix_columns_result)
    );

    // InvMixColumns #1 -- STATE path. Bypassed in FINAL_ROUND, exactly like
    // the forward mix_columns is.
    inv_mix_columns inv_mix_columns_state_inst (
        .state_in  (inv_shift_rows_result),
        .state_out (inv_mix_columns_result)
    );

    // InvMixColumns #2 -- KEY path. This second instance is the cost of the
    // equivalent inverse cipher: IMC(S ^ K) = IMC(S) ^ IMC(K) applies IMC to
    // two different operands, both needed in the same cycle, so one physical
    // instance can't serve both. See docs/decrypt_design.md section 5.
    inv_mix_columns inv_mix_columns_key_inst (
        .state_in  (current_round_key),
        .state_out (decrypted_round_key)
    );

    // K_10 (used first) and K_0 (used last) sit outside the round loop, so
    // they're XORed in raw. Only the nine middle keys K_1..K_9 get the IMC
    // transform. Every encrypt key is raw.
    assign round_key_for_ark = (decrypt && round_index != 4'd0 && round_index != 4'd10)
                             ? decrypted_round_key
                             : current_round_key;

    // Which datapath result feeds the XOR. INIT_ROUND is direction-agnostic
    // (bare state, no transform applied yet); the other two branches pick
    // forward vs inverse off `decrypt`.
    assign round_key_xor_in =
          (state == INIT_ROUND)  ? state_reg
        : (state == FINAL_ROUND) ? (decrypt ? inv_shift_rows_result  : shift_rows_result)
        :                          (decrypt ? inv_mix_columns_result : mix_columns_result);

    always@(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 'd0;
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
                nstate = WAIT_KEY;
            end
            WAIT_KEY: begin
                if (key_ready)
                    nstate = INIT_ROUND;
                else
                    nstate = WAIT_KEY;
            end
            INIT_ROUND: begin
                if (round0_done)
                    nstate = ROUNDS;
                else nstate = INIT_ROUND;
            end
            ROUNDS: begin
                if (decrypt ? (round_index == 'd1) : (round_index == 'd9))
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
            case(state)
                IDLE: begin
                    round_index <= 'd0;
                    if(start)
                    load <= 'd1;
                    else load <= 'd0;
                end
                LOAD: begin
                    load <= 'd1; //pulse load to key_expansion.v to load new cipher key
                    state_reg <= data_in; //plaintext, round 0
                end
                WAIT_KEY: begin
                    load <= 'd0; 
                    round_index <= (decrypt) ? 4'd10 : 4'd0;  
                end
                INIT_ROUND: begin
                    round_index <= (decrypt) ? 4'd9 : 4'd1;
                    state_reg   <= ark_result;
            end
                ROUNDS: begin
                    round_index <= (decrypt) ? round_index - 1'b1 : round_index + 1'b1; //increment round index every round
                    state_reg <= ark_result; //result of SubBytes->ShiftRows->MixColumns->AddRoundKey this round
                end
                FINAL_ROUND: begin
                    round_index <= (decrypt) ? 4'd0 : 4'd10; //hold at 10 (already 10 on entry from ROUNDS; DONE resets it anyway)
                    state_reg <= ark_result; //final round: SubBytes->ShiftRows->AddRoundKey(key10), no MixColumns
                end
                DONE: begin
                    round_index <= 'd0; //reset round index to 0 for next operation
                end
                default: begin
                    round_index <= 'd0;
                    load <= 'd0;
                end
              endcase
        end
    end

endmodule
