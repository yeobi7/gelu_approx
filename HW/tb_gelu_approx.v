module tb_gelu_approx;

    // DUT 파라미터
    parameter N          = 128;
    parameter DATA_W     = 8;
    parameter CHUNK_SIZE = 16;

    // 테스트벤치용 파라미터
    parameter INPUT_FILE  = "/home/yeobi/github/gelu_approx/SW/input_vector.mem";
    parameter OUTPUT_FILE = "/home/yeobi/github/gelu_approx/HW/hw_output.mem";

    reg                          i_clk;
    reg                          i_rstn;
    reg                          i_valid;
    reg signed [N*DATA_W-1:0]    i_x;

    wire                         o_done;
    wire signed [N*DATA_W-1:0]   o_gelu;

    reg signed [DATA_W-1:0]      mem_input[N-1:0];
    integer                      output_file_handle;

    gelu_approx #(
        .N(N),
        .DATA_W(DATA_W),
        .CHUNK_SIZE(CHUNK_SIZE)
    ) uut (
        .i_clk(i_clk),
        .i_rstn(i_rstn),
        .i_valid(i_valid),
        .i_x(i_x),
        .o_done(o_done),
        .o_gelu(o_gelu)
    );

  
    initial begin
        i_clk = 0;
        forever #5 i_clk = ~i_clk;
    end


    
    integer i;
    initial begin
        // --- 파일 읽기 및 초기화 ---
        $readmemh(INPUT_FILE, mem_input);
        
        $display("Test Start: Reading '%s' file.", INPUT_FILE);
        i_rstn = 1'b0;
        i_valid = 1'b0;
        i_x = 0;
        #20;
        i_rstn = 1'b1;
        #10;

        // --- 입력 벡터 주입 준비 ---
        for (i = 0; i < N; i = i + 1) begin
            i_x[(i*DATA_W) +: DATA_W] = mem_input[i];
        end

        // --- DUT 동작 시작 ---
        @(posedge i_clk);
        i_valid = 1'b1;
        $display("Driving input vector to DUT...");
        @(posedge i_clk);
        i_valid = 1'b0;

        // --- 결과 대기 ---
        @(posedge o_done);
        $display("Output vector received from DUT.");

        // --- 결과 파일로 저장 ---
        output_file_handle = $fopen(OUTPUT_FILE, "w");
        if (output_file_handle == 0) begin
            $display("ERROR: Could not open output file '%s'", OUTPUT_FILE);
            $finish;
        end

        for (i = 0; i < N; i = i + 1) begin
            // $fdisplayh는 자동으로 16진수(hex)로 값을 저장합니다.
            $fdisplayh(output_file_handle, o_gelu[(i*DATA_W) +: DATA_W]);
        end

        $fclose(output_file_handle);
        $display("HW output successfully written to '%s'.", OUTPUT_FILE);
        
        #20;
        $display("Simulation Finished. Now run '2_compare_results.py' to verify.");
        $finish;
    end

endmodule