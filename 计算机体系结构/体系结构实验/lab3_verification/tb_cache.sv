`timescale 1ns/1ps
module tb_cache;
    reg clk = 0;
    always #5 clk = ~clk;
    reg resetn = 0, cpu_req = 0;
    reg [31:0] cpu_addr = 0;
    wire [31:0] cache_rdata, araddr;
    wire cache_addr_ok, cache_data_ok, arvalid, rready;
    wire [3:0] arid;
    reg arready = 0, rvalid = 0, rlast = 0;
    reg [31:0] rdata = 0;
    reg [31:0] salt = 32'h13579bdf;
    reg [31:0] rng = 32'h31415926;
    reg active = 0, block_ar = 0;
    reg [31:0] burst_addr;
    reg [2:0] beat;
    reg [31:0] expected [0:99999];
    integer sent = 0, received = 0, misses = 0, cycles = 0;
    integer lifetime_responses = 0;
    reg stalled = 0;
    reg [31:0] held_addr;
    integer k, start_cycle, start_miss;
    cache dut (.*,.rid(4'd0));

    function [31:0] memory_word(input [31:0] addr);
        memory_word = ((addr ^ salt) * 32'h9e3779b1) ^
                      {addr[14:0], addr[31:15]} ^ 32'hc001cafe;
    endfunction
    function [31:0] wrapped_addr(input [31:0] addr, input [2:0] n);
        reg [2:0] bank;
        begin
            bank = addr[4:2] + n;
            wrapped_addr = {addr[31:5],bank,2'b00};
        end
    endfunction

    // Independent AXI slave: variable address delay and gaps between beats.
    always @(posedge clk) begin
        rng <= {rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
        if (!resetn) begin
            arready <= 0; rvalid <= 0; rlast <= 0;
            rdata <= 0; active <= 0; beat <= 0;
        end else begin
            arready <= !block_ar && !active && (rng[2:0] == 0);
            if (arvalid && arready) begin
                if (active || arid !== 0) $fatal(1,"Invalid AXI transaction");
                active <= 1; burst_addr <= araddr; beat <= 0;
                arready <= 0;
            end
            if (active) begin
                if (rvalid && rready) begin
                    rvalid <= 0;
                    if (rlast) active <= 0;
                    else beat <= beat + 3'd1;
                end else if (!rvalid && rng[4:3] != 0) begin
                    rvalid <= 1;
                    rlast <= (beat == 7);
                    rdata <= memory_word(wrapped_addr(burst_addr,beat));
                end
            end
        end
    end

    always @(posedge clk) begin
        if (!resetn) begin
            sent = 0; received = 0; misses = 0; cycles = 0; stalled = 0;
            if (cache_data_ok !== 0 || arvalid !== 0)
                $fatal(1,"Response/VALID asserted during reset");
        end else begin
            cycles = cycles + 1;
            if ($isunknown({cache_addr_ok,cache_data_ok,arvalid,rready}))
                $fatal(1,"Unknown control signal");
            if (arvalid && $isunknown({araddr,arid})) $fatal(1,"Unknown AR");
            if (stalled && (!arvalid || araddr !== held_addr))
                $fatal(1,"AXI AR changed under backpressure");
            stalled = arvalid && !arready;
            held_addr = araddr;
            if (cpu_req && cache_addr_ok) begin
                expected[sent] = memory_word(cpu_addr);
                sent = sent + 1;
            end
            if (cache_data_ok) begin
                if (received >= sent || cache_rdata !== expected[received])
                    $fatal(1,"Response %0d got %h expected %h",received,
                           cache_rdata,expected[received]);
                received = received + 1;
                lifetime_responses = lifetime_responses + 1;
            end
            if (arvalid && arready) misses = misses + 1;
        end
    end

    task send(input [31:0] addr);
        begin
            @(negedge clk); cpu_req = 1; cpu_addr = addr;
            do @(posedge clk); while (!cache_addr_ok);
        end
    endtask
    task drain;
        begin
            @(negedge clk); cpu_req = 0;
            wait (received == sent);
            wait (!active && dut.state == 0);
            @(negedge clk);
        end
    endtask
    task reset_cache;
        begin
            @(negedge clk); resetn = 0; cpu_req = 0;
            repeat (4) @(negedge clk);
            salt = salt ^ 32'h87654321;
            resetn = 1;
        end
    endtask
    task one(input [31:0] addr, input integer expected_misses);
        integer before_miss;
        begin
            before_miss = misses;
            send(addr); drain();
            if (misses-before_miss != expected_misses)
                $fatal(1,"Replacement error at %h: misses %0d expected %0d",
                    addr,misses-before_miss,expected_misses);
        end
    endtask

    initial begin
        repeat (5) @(negedge clk);
        resetn = 1;
        // Every possible critical-word offset, including wrap past bank 7.
        for (k=0;k<8;k=k+1) begin
            one(32'h80000000+k*32+k*4,1);
            for (integer j=0;j<8;j=j+1)
                one(32'h80000000+k*32+j*4,0);
        end
        $display("PASS: all eight WRAP offsets and complete-line hits");
        // Three addresses with the same index but different tags.
        one(32'h10000a00,1); one(32'h10001a00,1);
        one(32'h10000a00,0); one(32'h10002a00,1);
        one(32'h10000a00,0); one(32'h10001a00,1);
        $display("PASS: invalid-way priority and two-way LRU replacement");
        for (k=0;k<256;k=k+1) send(32'h20000000+k*4);
        drain(); start_cycle=cycles; start_miss=misses;
        for (k=0;k<2048;k=k+1) send(32'h20000000+(k%256)*4);
        drain();
        if (misses != start_miss || cycles-start_cycle > 2052)
            $fatal(1,"Warm hit throughput failed: %0d cycles",cycles-start_cycle);
        $display("PASS: 2048 pipelined hits in %0d cycles",cycles-start_cycle);
        // Random sets/tags/offsets with addresses beyond the course trace.
        for (k=0;k<6000;k=k+1) begin
            send({8'hd3,rng[23:2],2'b00});
            if (k%17==0) begin
                @(negedge clk); cpu_req=0;
                repeat (2) @(negedge clk);
            end
        end
        drain();
        $display("PASS: random requests, CPU bubbles and AXI stalls/gaps");
        reset_cache();
        one(32'h20000000,1); one(32'h20000004,0);
        $display("PASS: runtime reset invalidates old contents (memory salt changed)");
        // Reset while AR is waiting for READY.
        block_ar=1;
        send(32'hf000123c);
        @(negedge clk); cpu_req=0;
        wait (arvalid); repeat (5) @(negedge clk);
        reset_cache(); block_ar=0;
        one(32'hf000123c,1);
        // Reset after critical response but before refill completes.
        send(32'hf1005678);
        @(negedge clk); cpu_req=0;
        wait (cache_data_ok); @(negedge clk);
        reset_cache();
        one(32'hf1005678,1); one(32'hf100567c,0);
        $display("PASS: reset during AR stall and partial refill");
        $display("ALL TESTS PASSED: %0d checked responses",lifetime_responses);
        $finish;
    end
    initial begin
        #20000000;
        $fatal(1,"Watchdog timeout");
    end
endmodule
