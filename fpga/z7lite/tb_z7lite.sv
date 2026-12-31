`timescale 1ns/1ps

module tb_z7lite;
    logic clk = 0, key = 1, led1, led2;
    always #10 clk = ~clk;

    z7lite_top dut (
        .PL_CLK_50M(clk), 
        .PL_KEY1(key), 
        .PL_LED1(led1), 
        .PL_LED2(led2)
    );

    initial begin
        repeat (2000) @(negedge clk);

        if (led1 !== 1'b0) begin 
            $display("FAIL pertama led1=%b led2=%b pc=%h", led1, led2, dut.pc); 
            $finish; 
        end

        key = 0; repeat (20) @(negedge clk);
        if (led1 !== 1'b1) begin 
            $display("FAIL reset tidak mematikan LED1"); 
            $finish; 
        end
        
        key = 1; repeat (100) @(negedge clk);  
        repeat (250) @(negedge clk);
        key = 0; repeat (20) @(negedge clk); key = 1;
        repeat (2000) @(negedge clk);

        if (led1 !== 1'b0) $display("FAIL kedua led1=%b led2=%b", led1, led2);
        else               $display("PASS top papan, termasuk reset di tengah program");
        $finish;
    end
endmodule
