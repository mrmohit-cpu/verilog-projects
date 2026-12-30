//==============================================================================
// sync_fifo_tb.v : Self-checking testbench for sync_fifo
//------------------------------------------------------------------------------
// Structure
//   - Clock/reset generation
//   - Stimulus: directed tests + constrained-random phases
//   - Reference model + scoreboard: a cycle-accurate behavioural model checked
//     on EVERY clock edge (flags, count, read data, valid, overflow, underflow)
//   - Functional coverage counters with pass/fail criteria
//
// Timing discipline (avoids races):
//   - Inputs are driven on the NEGATIVE clock edge
//   - DUT outputs are sampled/checked at the POSITIVE edge, before the DUT's
//     non-blocking updates take effect
//
// Override parameters from the command line, e.g. with Icarus:
//   iverilog -g2012 -Ptb_sync_fifo.DEPTH=4 -Ptb_sync_fifo.DATA_WIDTH=32 ...
//==============================================================================
`timescale 1ns/1ps

module tb_sync_fifo;

    parameter DATA_WIDTH  = 8;
    parameter DEPTH       = 16;
    parameter RAND_CYCLES = 20000;
    parameter SEED        = 32'hC0FFEE;

    localparam ADDR_W = $clog2(DEPTH);

    // DUT signals
    reg                       clk = 0;
    reg                       rst = 1;
    reg                       wr_en = 0;
    reg  [DATA_WIDTH-1:0]     wr_data = 0;
    reg                       rd_en = 0;
    wire [DATA_WIDTH-1:0]     rd_data;
    wire                      rd_valid;
    wire                      full, empty;
    wire [ADDR_W:0]           count;
    wire                      overflow, underflow;

    sync_fifo #(.DATA_WIDTH(DATA_WIDTH), .DEPTH(DEPTH)) dut (
        .clk(clk), .rst(rst),
        .wr_en(wr_en), .wr_data(wr_data),
        .rd_en(rd_en), .rd_data(rd_data), .rd_valid(rd_valid),
        .full(full), .empty(empty), .count(count),
        .overflow(overflow), .underflow(underflow)
    );

    always #5 clk = ~clk;   // 100 MHz

    //--------------------------------------------------------------------------
    // Reference model state
    //--------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] m_mem [0:DEPTH-1];
    integer m_wr, m_rd, m_cnt;      // model write idx, read idx, occupancy
    reg                  m_rst_seen;

    // Expectations carried to the next clock edge (registered outputs)
    reg                  exp_valid;
    reg [DATA_WIDTH-1:0] exp_data;
    reg                  exp_ovf, exp_unf;

    integer errors;
    integer checks;

    // Coverage counters
    integer cov_full, cov_empty, cov_ovf, cov_unf, cov_rw_both, cov_rw_mid,
            cov_wrap_w, cov_wrap_r, cov_rst_mid;

    //--------------------------------------------------------------------------
    // Scoreboard / monitor : runs at every posedge
    //--------------------------------------------------------------------------
    always @(posedge clk) begin : scoreboard
        reg do_w, do_r;

        if (rst) begin
            // Model reset (blocking assignments, intentional)
            m_wr = 0; m_rd = 0; m_cnt = 0;
            exp_valid = 0; exp_ovf = 0; exp_unf = 0;
            m_rst_seen = 1;
        end else if (m_rst_seen) begin
            //---- 1. Check outputs that reflect the PREVIOUS edge's activity
            checks = checks + 1;
            if (rd_valid !== exp_valid) begin
                errors = errors + 1;
                $display("[%0t] ERROR rd_valid=%b expected %b", $time, rd_valid, exp_valid);
            end
            if (exp_valid && (rd_data !== exp_data)) begin
                errors = errors + 1;
                $display("[%0t] ERROR rd_data=%0h expected %0h", $time, rd_data, exp_data);
            end
            if (overflow !== exp_ovf) begin
                errors = errors + 1;
                $display("[%0t] ERROR overflow=%b expected %b", $time, overflow, exp_ovf);
            end
            if (underflow !== exp_unf) begin
                errors = errors + 1;
                $display("[%0t] ERROR underflow=%b expected %b", $time, underflow, exp_unf);
            end

            //---- 2. Check flags/count for the CURRENT state
            if (full !== (m_cnt == DEPTH)) begin
                errors = errors + 1;
                $display("[%0t] ERROR full=%b expected %b (model count=%0d)", $time, full, (m_cnt==DEPTH), m_cnt);
            end
            if (empty !== (m_cnt == 0)) begin
                errors = errors + 1;
                $display("[%0t] ERROR empty=%b expected %b (model count=%0d)", $time, empty, (m_cnt==0), m_cnt);
            end
            if (count !== m_cnt) begin
                errors = errors + 1;
                $display("[%0t] ERROR count=%0d expected %0d", $time, count, m_cnt);
            end

            //---- 3. Advance the model using this edge's inputs
            do_w = wr_en && (m_cnt != DEPTH);
            do_r = rd_en && (m_cnt != 0);

            // Coverage
            if (m_cnt == DEPTH)           cov_full = cov_full + 1;
            if (m_cnt == 0)               cov_empty = cov_empty + 1;
            if (wr_en && m_cnt == DEPTH)  cov_ovf = cov_ovf + 1;
            if (rd_en && m_cnt == 0)      cov_unf = cov_unf + 1;
            if (do_w && do_r) begin
                cov_rw_both = cov_rw_both + 1;
                if (m_cnt > 0 && m_cnt < DEPTH) cov_rw_mid = cov_rw_mid + 1;
            end
            if (do_w && m_wr == DEPTH-1)  cov_wrap_w = cov_wrap_w + 1;
            if (do_r && m_rd == DEPTH-1)  cov_wrap_r = cov_wrap_r + 1;

            exp_ovf   = wr_en && (m_cnt == DEPTH);
            exp_unf   = rd_en && (m_cnt == 0);
            exp_valid = do_r;
            if (do_r) exp_data = m_mem[m_rd];   // value stored BEFORE this edge

            if (do_w) begin
                m_mem[m_wr] = wr_data;
                m_wr = (m_wr + 1) % DEPTH;
            end
            if (do_r) m_rd = (m_rd + 1) % DEPTH;
            m_cnt = m_cnt + (do_w ? 1 : 0) - (do_r ? 1 : 0);
        end
    end

    //--------------------------------------------------------------------------
    // Stimulus helper tasks (all drive on negedge)
    //--------------------------------------------------------------------------
    integer seed_v;
    reg [DATA_WIDTH-1:0] next_data;

    task drive(input w, input r);
    begin
        @(negedge clk);
        wr_en   = w;
        rd_en   = r;
        wr_data = next_data;
        // Always-changing, non-trivial data pattern so stale/duplicate data is caught
        if (w) next_data = next_data * 5 + 3;
    end
    endtask

    task idle(input integer n);
        integer k;
    begin
        for (k = 0; k < n; k = k + 1) drive(0, 0);
    end
    endtask

    task do_reset(input integer n);
        integer k;
    begin
        @(negedge clk);
        rst = 1; wr_en = 0; rd_en = 0;
        for (k = 0; k < n; k = k + 1) @(negedge clk);
        rst = 0;
    end
    endtask

    task random_phase(input integer cycles, input integer wr_prob, input integer rd_prob);
        // wr_prob / rd_prob are percentages 0..100
        integer k, rw, rr;
    begin
        for (k = 0; k < cycles; k = k + 1) begin
            rw = {$random(seed_v)} % 100;
            rr = {$random(seed_v)} % 100;
            drive(rw < wr_prob, rr < rd_prob);
        end
    end
    endtask

    //--------------------------------------------------------------------------
    // Main test sequence
    //--------------------------------------------------------------------------
    integer i;

    initial begin
        errors = 0; checks = 0;
        cov_full = 0; cov_empty = 0; cov_ovf = 0; cov_unf = 0;
        cov_rw_both = 0; cov_rw_mid = 0; cov_wrap_w = 0; cov_wrap_r = 0; cov_rst_mid = 0;
        m_rst_seen = 0;
        exp_valid = 0; exp_data = 0; exp_ovf = 0; exp_unf = 0;
        m_wr = 0; m_rd = 0; m_cnt = 0;
        seed_v = SEED;
        next_data = 1;

        //$dumpfile("sim/sync_fifo.vcd");
        //$dumpvars(0, tb_sync_fifo);

        $display("=== sync_fifo TB: DATA_WIDTH=%0d DEPTH=%0d ===", DATA_WIDTH, DEPTH);

        // ---- Test 1: reset state
        do_reset(3);
        idle(2);

        // ---- Test 2: read from empty (underflow)
        $display("[TEST 2] underflow on empty");
        for (i = 0; i < 3; i = i + 1) drive(0, 1);
        idle(2);

        // ---- Test 3: fill completely, then overflow attempts
        $display("[TEST 3] fill to full + overflow attempts");
        for (i = 0; i < DEPTH; i = i + 1) drive(1, 0);
        for (i = 0; i < 4; i = i + 1)     drive(1, 0);   // overflow
        idle(2);

        // ---- Test 4: drain completely, then underflow attempts
        $display("[TEST 4] drain to empty + underflow attempts");
        for (i = 0; i < DEPTH; i = i + 1) drive(0, 1);
        for (i = 0; i < 4; i = i + 1)     drive(0, 1);   // underflow
        idle(2);

        // ---- Test 5: simultaneous read/write while empty
        //      (write accepted, read blocked)
        $display("[TEST 5] simultaneous r/w when empty");
        drive(1, 1);
        drive(1, 1);
        idle(2);

        // ---- Test 6: simultaneous read/write while full
        //      (write blocked, read accepted)
        $display("[TEST 6] simultaneous r/w when full");
        for (i = 0; i < DEPTH; i = i + 1) drive(1, 0);
        drive(1, 1);
        drive(1, 1);
        drive(1, 1);
        idle(2);

        // ---- Test 7: simultaneous read/write in the middle (streaming)
        $display("[TEST 7] simultaneous r/w, partially filled");
        for (i = 0; i < DEPTH*3; i = i + 1) drive(1, 1);
        idle(2);

        // ---- Test 8: pointer wrap-around (several full laps)
        $display("[TEST 8] pointer wrap-around");
        for (i = 0; i < DEPTH*5; i = i + 1) begin
            drive(1, 0);
            drive(1, 0);
            drive(0, 1);
        end
        for (i = 0; i < DEPTH*2; i = i + 1) drive(0, 1);
        idle(2);

        // ---- Test 9: reset while data is stored
        $display("[TEST 9] reset with data in FIFO");
        for (i = 0; i < DEPTH/2 + 1; i = i + 1) drive(1, 0);
        cov_rst_mid = cov_rst_mid + 1;
        do_reset(2);
        idle(2);
        for (i = 0; i < 4; i = i + 1) drive(1, 0);   // FIFO must work after reset
        for (i = 0; i < 4; i = i + 1) drive(0, 1);
        idle(2);

        // ---- Test 10: constrained-random phases (different traffic shapes)
        $display("[TEST 10] constrained random");
        random_phase(RAND_CYCLES/4, 80, 20);   // write-heavy -> hits full
        random_phase(RAND_CYCLES/4, 20, 80);   // read-heavy  -> hits empty
        random_phase(RAND_CYCLES/4, 50, 50);   // balanced
        random_phase(RAND_CYCLES/4, 95, 95);   // near-saturated streaming
        idle(3);

        // ---- Test 11: random traffic with mid-stream resets
        $display("[TEST 11] random traffic with mid-stream resets");
        for (i = 0; i < 5; i = i + 1) begin
            random_phase(200, 70, 40);
            cov_rst_mid = cov_rst_mid + 1;
            do_reset(1 + i % 2);
        end
        random_phase(200, 50, 50);
        idle(3);   // let the last registered outputs be checked

        //-----------------------------------------------------------------
        // Coverage report + final verdict
        //-----------------------------------------------------------------
        $display("-------------------- COVERAGE --------------------");
        $display(" cycles at full            : %0d", cov_full);
        $display(" cycles at empty           : %0d", cov_empty);
        $display(" overflow attempts         : %0d", cov_ovf);
        $display(" underflow attempts        : %0d", cov_unf);
        $display(" simultaneous r/w accepted : %0d (mid-level: %0d)", cov_rw_both, cov_rw_mid);
        $display(" write-pointer wraps       : %0d", cov_wrap_w);
        $display(" read-pointer wraps        : %0d", cov_wrap_r);
        $display(" resets with data in FIFO  : %0d", cov_rst_mid);
        $display(" total scoreboard checks   : %0d", checks);

        if (cov_full == 0 || cov_empty == 0 || cov_ovf == 0 || cov_unf == 0 ||
            cov_rw_mid == 0 || cov_wrap_w == 0 || cov_wrap_r == 0) begin
            errors = errors + 1;
            $display("ERROR: coverage goals not met -- test is not exercising all corners");
        end

        if (errors == 0) $display("TEST PASSED");
        else             $display("TEST FAILED: %0d errors", errors);
        $finish;
    end

    // Watchdog
    initial begin
        #50_000_000;
        $display("TEST FAILED: watchdog timeout");
        $finish;
    end

endmodule
