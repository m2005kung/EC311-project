`timescale 1ns/1ps
module v11_keyboard_tb;
 reg clk=0,rst=1,enable=1,rx_valid=0;
 reg [7:0] rx_byte=0;
 wire [3:0] focus;
 wire [1:0] index_sel;
 wire [2:0] range_sel;
 wire line_mode,modal,sell_mode,dollars_mode;
 wire [15:0] quantity;
 v11_keyboard dut(clk,rst,enable,rx_byte,rx_valid,focus,index_sel,
 range_sel,line_mode,modal,sell_mode,dollars_mode,quantity);
 always #5 clk=~clk;
 task send(input [7:0] c);begin
 @(negedge clk);rx_byte=c;rx_valid=1;
 @(negedge clk);rx_valid=0;
 end endtask
 task right;begin send(8'h1b);send("[");send("C");end endtask
 integer errors=0;
 initial begin
 repeat(3) @(negedge clk);rst=0;
 right();right();right();
 if(focus!==3) begin $display("FAIL focus %d",focus);errors=errors+1;end
 send(8'h0d);
 if(range_sel!==0) begin $display("FAIL range %d",range_sel);errors=errors+1;end
 repeat(7) right();
 if(focus!==10) begin $display("FAIL buy focus %d",focus);errors=errors+1;end
 send(8'h0d);
 if(!modal) begin $display("FAIL modal");errors=errors+1;end
 send("5");
 if(quantity!==15) begin $display("FAIL qty");errors=errors+1;end
 send(8'h0d);
 if(modal) begin $display("FAIL close");errors=errors+1;end
 if(errors==0)$display("ALL TESTS PASSED");
 else $display("%0d TEST(S) FAILED",errors);
 $finish;
 end
endmodule
