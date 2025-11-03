module gelu_approx #(
    parameter N          = 128,
    parameter DATA_W     = 8,
    parameter CHUNK_SIZE = 16
) (
    input                               i_clk,
    input                               i_rstn,

    input                               i_valid,
    input      signed [DATA_W*N-1:0]    i_x,

    output                              o_done,
    output reg signed [DATA_W*N-1:0]    o_gelu
);


    // FSM states
    localparam IDLE   = 2'd0;
    localparam BUSY   = 2'd1;
    localparam DONE   = 2'd2;

    // --- GELU Fixed-Point & Pre-calculated Constants ---
    localparam NUM_CHUNK = N / CHUNK_SIZE;
    localparam FRAC_BITS = 12;
    localparam signed [15:0] INV_SQRT2 = 16'sd2896;  // 0.707 * 2^12
    localparam signed [15:0] A         = -16'sd1183; // -0.2888 * 2^12
    localparam signed [15:0] B         = -16'sd7246; // -1.769 * 2^12
    localparam signed [15:0] NEG_B     = 16'sd7246;  // 1.769 * 2^12
    localparam signed [15:0] ONE       = 16'sd4096;  // 1.0 * 2^12
    
    // Extend bit-width for comparison 
    localparam signed [23:0] EXTEND_NEG_B = 24'sd7246;
    localparam signed [23:0] EXTEND_ONE   = 24'sd4096;


    // --- F/F ---
    reg [1:0]                      c_state,     n_state;
    reg [$clog2(NUM_CHUNK)-1:0]    c_chunk_cnt, n_chunk_cnt;


    // ------------------ Sequential Logic ------------------
    always @(posedge i_clk or negedge i_rstn) 
    begin
        if (!i_rstn) 
        begin
            c_state     <= 0; 
            c_chunk_cnt <= 0;
        end 
        else 
        begin
            c_state     <= n_state;
            c_chunk_cnt <= n_chunk_cnt;
        end
    end


    // ---------------------- n_state ----------------------
    always @(*)
    begin
        n_state = c_state;
        case(c_state)
            IDLE    : if (i_valid)                      n_state = BUSY;
            BUSY    : if (c_chunk_cnt == NUM_CHUNK-1)   n_state = DONE;
            DONE    :                                   n_state = IDLE;
        endcase
    end


    // ---------------------- n_cnt ----------------------
    always @(*) 
    begin
        n_chunk_cnt = c_chunk_cnt;
        case(c_state)
            IDLE    :                                   n_chunk_cnt = 0;
            BUSY    : if (c_chunk_cnt < NUM_CHUNK-1)    n_chunk_cnt = c_chunk_cnt + 1;
        endcase
    end




    // --- Datapath ---
    wire signed [DATA_W-1:0] selected_x[CHUNK_SIZE-1:0];
    wire signed [DATA_W-1:0] processed_chunk[CHUNK_SIZE-1:0];


    /////////////// Select a 16-element chunk from the input vector ///////////////
    genvar i_selected;
    generate
        for (i_selected = 0; i_selected < CHUNK_SIZE; i_selected = i_selected + 1) 
        begin : gen_input_mux
            assign selected_x[i_selected] = i_x[(c_chunk_cnt * CHUNK_SIZE * DATA_W) + (i_selected * DATA_W) +: DATA_W];
        end
    endgenerate


    /////////////// 16-wide Parallel GELU Units  ///////////////
    genvar j;
    generate
        for (j = 0; j < CHUNK_SIZE; j = j + 1) 
        begin : gen_parallel_gelu
            
            wire signed [23:0] z = selected_x[j] * INV_SQRT2;   // z : input of the l_erf
            wire z_sign = z[23];

            wire signed [23:0] abs_z  = z_sign ? -z : z;
            wire signed [23:0] x_clip = (abs_z < EXTEND_NEG_B) ? abs_z : EXTEND_NEG_B;
            wire signed [23:0] add_b  = x_clip + B;
            
            // --- Hybrid Square Logic ---
            wire signed [11:0] H = add_b[23:12];
            wire signed [11:0] L = add_b[11:0];

            wire signed [23:0] H_sq = H * H;
            wire signed [23:0] L_sq = L * L;
            wire signed [23:0] HxL  = H * L;

            wire signed [47:0] temp_squared = (H_sq << 24) + (HxL << 13) + L_sq;
            // --- end square logic ---

            wire signed [23:0] scaled_squared = temp_squared >>> FRAC_BITS;
            wire signed [39:0] mul_a = scaled_squared * A;
            wire signed [23:0] scaled_mul_a = mul_a >>> FRAC_BITS;

            wire signed [23:0] l_erf_poly = scaled_mul_a + EXTEND_ONE;
            wire signed [23:0] l_erf = z_sign ? -l_erf_poly : l_erf_poly;
            
            wire signed [23:0] final_term = (EXTEND_ONE + l_erf) >>> 1; // 0.5 * (1 + erf)
            
            wire signed [31:0] y_full = selected_x[j] * final_term;
            wire signed [19:0] y_scaled = y_full >>> FRAC_BITS;
            
            assign processed_chunk[j] = (y_scaled > 127)  ? 127 :
                                        (y_scaled < -128) ? -128 :
                                        y_scaled[DATA_W-1:0];
        end
    endgenerate

    /////////////// Flattening and Output ///////////////
    integer k;

    always @(posedge i_clk) 
    begin
        if (c_state == BUSY) 
        begin
            for (k = 0; k < CHUNK_SIZE; k = k + 1) begin
                o_gelu[(c_chunk_cnt * CHUNK_SIZE * DATA_W) + (k * DATA_W) +: DATA_W] <= processed_chunk[k];
            end
        end
    end

    assign o_done = (c_state == DONE) ? 1 : 0;

endmodule






