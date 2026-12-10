# Batch simulation of the I2C core: vlog -> vopt -> vsim -c, one log per run
# make sim		my core (rtl/)
# make sim RTL=book	reference core in $(DUT_ROOT) 
# make sim RTL=B5	bug-injected core B5 in $(DUT_ROOT)/bugs
# make clean 

RTL		?= mine
TOP		?= tb_i2c_core
SEED		?= 1
DUT_ROOT 	?= ../../dut
PASS_MSG 	?= KET QUA: DAT

ifeq ($(RTL),mine)
  RTL_F := rtl_mine.f
else ifeq ($(RTL),book)
  RTL_F := rtl_ext.f
  export EXT_DIR := $(abspath $(DUT_ROOT))
else
  RTL_F := rtl_ext.f
  export EXT_DIR := $(abspath $(DUT_ROOT)/bugs/$(RTL))
endif

BUILD  := build/$(RTL)
WORK   := $(BUILD)/work
LOG    := logs/$(TOP)_$(RTL)_$(SEED).log

.PHONY : compile sim clean

compile:
	@if [ -n "$(EXT_DIR)" ] && [ ! -d "$(EXT_DIR)" ];  then \
	  echo "NO CORE: $(EXT_DIR)"; exit 1; fi
	@mkdir -p $(BUILD) logs
	@test -d $(WORK) || vlib $(WORK) > /dev/null
	@vlog -sv -timescale 1ns/1ps -work $(WORK) -f $(RTL_F) -f tb.f \
	  -l $(BUILD)/vlog.log > /dev/null \
	  || { echo "COMPILE FAILED: $(BUILD)/vlog.log"; exit 1; }
	@vopt -work $(WORK) $(TOP) -o $(TOP)_opt -l $(BUILD)/vopt.log > /dev/null \
	  || { echo "COMPILE FAILED: $(BUILD)/vopt.log"; exit 1; }

sim: compile
	@vsim -c -lib $(WORK) $(TOP)_opt -sv_seed $(SEED) -l $(LOG) \
	  -do "run -all; quit -f" > /dev/null
	@if grep -q "$(PASS_MSG)" $(LOG) && ! grep -qE '\*\* (Error|Fatal)' $(LOG); \
	  then echo "PASS    RTL=$(RTL)    $(LOG)"; \
	  else echo "FAIL    RTL=$(RTL)    $(LOG)"; exit 1; fi
	  
	  
clean:
	rm -rf build logs transcript
	

	
