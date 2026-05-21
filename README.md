# AccelFuse

## Building Hardware
```bash
wget https://github.com/OPAE/intel-fpga-bbb/archive/refs/tags/1.1.0-2.tar.gz
tar -xf 1.1.0-2.tar.gz
cd hw
afu_synth_setup --source rtl/build_configs/loopback_mmio_pac_a10_decompress.txt build
cd build
$OPAE_PLATFORM_ROOT/bin/run.sh
```

## Building Software
```bash
cd sw
mkdir build && cd build
cmake ..
make -j
```