# Bộ giải mã Viterbi K=3 và kiểm chứng theo testplan

Decoder hard-decision K=3, rate 1/2, generator (7,5) octal. Mỗi frame nhận
16 bit mã hóa và trả 8 bit thông tin, bắt đầu từ state 00, không bắt buộc tail bit.
Năm khối chính là **BMU, ACS Unit, Best State, Control và Traceback**.

Testbench bám theo 17 mục trong `viterbi_top_vplan-v3.xlsx`: **16 mục chức năng**
và **một mục code coverage**. Các tên file trong workbook là đề xuất; bảng dưới
ghi tên file thực tế. Workbook gốc được giữ nguyên.

## 1. Chạy nhanh

Từ gốc project, chuyển vào `sim`, dùng QuestaSim hỗ trợ SystemVerilog và GNU Make:

```powershell
cd .\sim
Set-Alias make mingw32-make
make sim VSIM=C:/questasim64_10.2c/win64/vsim.exe
make golden VSIM=C:/questasim64_10.2c/win64/vsim.exe
```

Nếu `vsim` đã có trong PATH, bỏ đối số `VSIM=...`.
`make sim` chạy sáu suite, kiểm tra đủ 16 mục chức năng, thu UCDB và gộp báo cáo
coverage. Kết quả chức năng và coverage được báo riêng. `make golden` chạy thêm
bộ file golden hiện có, không nằm trong sáu suite mặc định.

| Lệnh | Tác dụng |
|---|---|
| `make sim` | Sáu suite chức năng, seed 12345, thu và báo raw coverage |
| `make top` hoặc `make sim SUITE=top` | Mười mục top, gồm reset, giao tiếp, giải mã và lỗi kênh |
| `make traceback` | Hai mục kiểm riêng survivor memory và truy vết |
| `make bmu`, `make acs`, `make acsu`, `make best` | Chạy từng unit suite |
| `make golden` | So với hai file input/output golden |
| `make coverage` | Chạy mới toàn bộ regression; trả mã lỗi nếu bất kỳ metric áp dụng nào chưa đạt 100% |
| `make report` | Gộp/báo các UCDB hiện có của sáu suite; không chạy lại test |
| `make report STRICT_COVERAGE=1` | Áp dụng gate 100% trên các UCDB hiện có |
| `make compile` | Chỉ biên dịch |
| `make gui` | GUI suite top tại 0 ns; dùng Run hoặc `run -all` |
| `make gui SUITE=traceback RUN=1` | GUI traceback và chạy ngay |
| `make top SEED=24680` | Tái lập stress với seed khác |
| `make top FULL_DOUBLE=1` | Quét đủ 30.720 trường hợp lỗi hai bit |
| `make top EXHAUSTIVE=1` | Bổ sung toàn bộ 65.536 frame nhận có thể có |
| `make sim COVERAGE=0` | Chạy chức năng, không thu/gộp coverage |
| `make clean` | Xóa riêng `sim/build`; đóng phiên mô phỏng dùng build trước |

`SUITE` nhận `all, bmu, acs, acsu, best, traceback, top, golden`.
`all` là `bmu acs acsu best traceback top`; GUI chỉ load một suite mỗi lần.
`COVERAGE`, `STRICT_COVERAGE`, `FULL_DOUBLE`, `EXHAUSTIVE`, `RUN` nhận 0 hoặc 1.

## 2. Mapping 17 mục testplan

Các file trong bảng thuộc `tb/tb_ver1/`, trừ dòng coverage.

| ID | Task / checker | File thực tế | Suite |
|---|---|---|---|
| 1.1.1 | `test_initial_reset` | `tb_viterbi_env.sv` | top |
| 1.1.2 | `test_midframe_reset` | `tb_viterbi_env.sv` | top |
| 1.2.1 | `test_enable_control` | `tb_viterbi_env.sv` | top |
| 2.1.1 | `test_frame_arrival` | `tb_viterbi_env.sv` | top |
| 2.1.2 | `test_input_latching` | `tb_viterbi_env.sv` | top |
| 2.2.1 | `test_output_timing` | `tb_viterbi_env.sv` | top |
| 2.2.2 | `test_output_integrity` | `tb_viterbi_env.sv` | top |
| 3.1.1 | `test_bmu` | `tb_viterbi_branch_metrics.sv` | bmu |
| 4.1.1 | `test_acs` | `tb_viterbi_acs.sv` | acs |
| 4.2.1 | `test_acs_unit` | `tb_viterbi_acs_unit.sv` | acsu |
| 4.3.1 | `test_best_state` | `tb_viterbi_best_state.sv` | best |
| 5.1.1 | `test_traceback_operation` | `tb_viterbi_traceback.sv` | traceback |
| 5.1.2 | `test_traceback_output` | `tb_viterbi_traceback.sv` | traceback |
| 6.1.1 | `test_noise_free` | `tb_viterbi_env.sv` | top |
| 6.1.2 | `test_error_injection` | `tb_viterbi_env.sv` | top |
| 6.2.1 | `test_golden_stress` | `tb_viterbi_env.sv` | top |
| 7.1.1 | `viterbi_report_coverage` / raw 100% gate | `sim/coverage.do` | coverage |

Log in dạng `VPLAN 4.1.1 PASS: test_acs`. `test_passed` chỉ được đặt sau
khi suite hoàn tất tất cả kiểm tra. Runner kiểm cờ này sau mô phỏng; test bị
dừng giữa chừng hoặc fail trả mã lỗi, kể cả chưa đến watchdog.

## 3. Phạm vi kiểm chứng

- **Reset:** kiểm bất đồng bộ trước cạnh lên đầu tiên và giữa các cạnh clock,
  với enable thấp/cao. Reset tại từng DECODE index 0..7, SELECT, từng traceback
  index 7..0 và khi output_done đang cao. Kiểm abort, 20 chu kỳ không có done
  cũ, rồi frame phục hồi ghi lại toàn bộ survivor memory.
- **Giao tiếp:** enable một chu kỳ, giữ cao, hạ sau acceptance, bỏ qua enable
  khi busy tại N+1..N+17; đổi bus sau khi chốt. Frame nối tiếp tại N+18,
  khoảng nghỉ 1..20 chu kỳ, thêm khoảng nghỉ 64 và 128 chu kỳ.
- **BMU:** đủ 16 khoảng cách Hamming và đối xứng.
- **ACS:** đủ 32 × 32 × 3 × 3 = 9.216 tổ hợp hợp lệ; so sánh sau bão hòa,
  infinity, tie và hai chiều của saturation-induced tie. Thêm một vector
  trở về zero có kiểm tra để đủ hai chiều toggle.
- **ACS Unit:** tất cả symbol và destination, packing metric, predecessor
  thắng/hòa, boundary metric, chuỗi trellis và 1.000 bộ metric ngẫu nhiên.
- **Best State:** unique minimum, mọi tập con tied minima ở nhiều mức metric,
  all-equal và all-INFINITY; tie chọn state nhỏ nhất.
- **Traceback:** RAM 8 × 4, entry phân biệt, chặn ghi khi disable; chốt đủ bốn
  best_state; đúng tám bước, lookahead, predecessor, thứ tự bit, bit cuối,
  không underflow/extra traversal, output retention và reset/recovery.
  Không dùng start-while-busy làm yêu cầu vì giao thức top không phát trường hợp đó.
- **Giải mã:** đủ 256 message sạch; 4.096 single-bit error; mặc định 2.048
  double-bit error theo tám cặp vị trí bao phủ 16 bit. `FULL_DOUBLE=1` mở rộng
  lên đủ 30.720 double-bit error. Thống kê original-message recovery và
  ambiguous cases riêng; PASS dựa vào golden decoder, không dựa vào tỷ lệ sửa lỗi.
- **Stress:** bốn mẫu dữ liệu cực trị, 512 frame nhận ngẫu nhiên với spacing
  0..20, kiểm frame sạch sau từng nhóm 64 frame và sau stress. Có watchdog.
  `EXHAUSTIVE=1` thêm toàn bộ 65.536 từ nhận.

`viterbi_env_pkg.sv` chứa mô hình encoder/golden độc lập. Golden decoder tìm
khoảng cách Hamming nhỏ nhất trên 256 codeword; khi hòa, chọn message có giá trị
đảo thứ tự tám bit nhỏ nhất, tương ứng quy tắc tie của RTL. Codebook được cache
để tăng tốc, không thay thuật toán bằng cách đọc survivor hoặc output của DUT.

`viterbi_top_monitor.svh` quan sát acceptance tại cạnh lên với FSM trước cạnh
ở IDLE và enable=1. Scoreboard đưa frame vào hàng đợi, tính golden, đòi đúng
một completion tại N+17 và flush pending khi reset. Cuối test phải có
`accepted = completed + aborted`, pending=0. Monitor cũng kiểm known outputs,
output hold và không có thay đổi giữa các cạnh lên.
`viterbi_control_checks.svh` đối chiếu từng bước metric, survivor và traceback
qua `dut.control` và `dut.traceback`; không ghi/force nội bộ DUT.

## 4. Timing và quy tắc RTL được kiểm

| Cạnh tính từ acceptance N | Công việc |
|---|---|
| N | Chốt input, khởi tạo metric |
| N+1..N+8 | Tám lần cập nhật metric và ghi survivor |
| N+9 | Chốt best_state, bắt đầu traceback |
| N+10..N+17 | Tám bước truy vết, commit output và done tại N+17 |
| N+18 | Nhận frame kế tiếp nếu enable=1 |

Testplan ghi mốc 18 chu kỳ là target cần xác nhận. Trên RTL hiện tại,
**acceptance-to-done là 17 chu kỳ**; **khoảng cách acceptance tối thiểu là 18**.
Checker dùng quy ước lấy mẫu sau cạnh lên 0,1 ns; driver kiểm sau cạnh 0,2 ns.
Clock testbench 5 ns tương ứng latency 85 ns và frame interval tối thiểu 90 ns.

`tb_done = tb_busy && traceback_index==0` là lookahead nội bộ trước cạnh chốt
bit cuối. Control bật `output_done` tại chính cạnh Traceback chốt `output_data`.
Bên ngoài chỉ dùng `output_done`, một xung dài một chu kỳ; dữ liệu giữ đến
completion tiếp theo hoặc reset.

Metric 5 bit, infinity=31, cộng bão hòa trước so sánh. Metric đóng gói
`{PM11,PM10,PM01,PM00}`, state 00 tại [4:0]. Symbol đọc từ
`input_data[15:14]` xuống [1:0]; bit thông tin đầu ở `output_data[7]`.
Tie ACS chọn predecessor older-bit=0; tie Best State chọn chỉ số thấp nhất.
Enable khi busy bị bỏ qua, không xếp hàng yêu cầu.

## 5. Golden file

`tb/golden_inout/input.txt` chứa frame 16 ký tự nhị phân mỗi từ;
`output.txt` chứa expected 8 ký tự nhị phân tương ứng. Bộ hiện tại có 1.025 cặp.
Test đọc đến EOF, kiểm độ rộng, ký tự, số lượng và file rỗng. Expected lấy trực
tiếp từ file output. Mỗi vector kiểm latency, done pulse, kết quả và output hold.

```powershell
make golden "GOLDEN_DIR=E:/data/golden_inout"
make golden "GOLDEN_INPUT=E:/data/rx.txt" "GOLDEN_OUTPUT=E:/data/expected.txt"
```

## 6. Code coverage và kết quả hiện tại

Chỉ bảy file trong `src/files.f` được biên dịch với `+cover=bcesft`;
testbench/reference model không nằm trong mẫu số coverage. UCDB từng suite
được merge và báo **theo design unit** trên toàn regression; không yêu cầu
mỗi instance trong top đạt các tổ hợp chỉ được cung cấp ở unit test.

`make sim` kiểm chức năng và xuất raw coverage. `make coverage` chạy mới
regression và chỉ PASS mục 7.1.1 khi **hits == active cho mọi metric áp dụng
của từng RTL unit**. Không dùng trung bình tổng hoặc phần trăm đã làm tròn.
Metric có active=0 được ghi N/A.

Với RTL được cung cấp, 16/16 mục chức năng PASS, top hoàn tất 7.014 frame,
reset hủy 17 frame; golden riêng PASS 1.025 cặp. Raw coverage còn **18 điểm
unreachable**, nên mục 7.1.1 vẫn **OPEN**, và `make coverage` trả mã lỗi:

| Unit | Statement | Branch | Toggle | FSM state / transition |
|---|---|---|---|---|
| BMU | 4/4 | N/A | 20/20 | N/A |
| ACS | 6/6 | 6/6 | 84/84 | N/A |
| ACS Unit | N/A | N/A | 104/104 | N/A |
| Best State | 5/5 | 6/6 | 68/68 | N/A |
| Control | 21/22 | 12/13 | 80/84 | 4/4 và 7/7 |
| Traceback | 21/21 | 9/9 | 90/90 | N/A |
| Top | N/A | N/A | 168/180 | N/A |

FEC expression coverage của Traceback là 2/2; các FEC condition/expression khác
không có active terms theo instrumentation của Questa 10.2c.
Nhánh default FSM và một số bit metric không thể đạt qua stimulus hợp lệ.
Xem [sim/coverage_notes.md](sim/coverage_notes.md) và phép chứng minh
[sim/check_metric_bounds.py](sim/check_metric_bounds.py). Flow không tự exclude
các điểm này hoặc force RTL để làm tăng coverage.

## 7. File và output

| Đường dẫn | Nội dung |
|---|---|
| `src/` | Bảy module RTL; top kết nối năm khối chính, ACS là phần tử con của ACS Unit |
| `tb/tb_ver1/` | Sáu suite, golden suite, interface, model và checker |
| `sim/Makefile` | Chọn suite, seed, coverage và tùy chọn sweep |
| `sim/run.do` | Đọc RTL file list, compile, load, chạy và kiểm hoàn tất |
| `sim/coverage.do` | Merge UCDB, report và gate theo số đếm chính xác |
| `sim/build/sim_all_transcript.log` | Log regression mặc định |
| `sim/build/sim_golden_transcript.log` | Log golden riêng |
| `sim/build/<suite>.wlf`, `<suite>.ucdb` | Waveform và coverage từng suite |
| `sim/build/regression_merged.ucdb` | Coverage đã gộp |
| `sim/build/regression_coverage.txt` | Tóm tắt từng unit/metric |
| `sim/build/regression_uncovered.txt` | Chi tiết điểm chưa cover |
| `sim/build/regression_coverage_gate.txt` | PASS/OPEN/N/A theo số đếm |
| `sim/build/regression_coverage.xml` | Coverage XML |
| `sim/build/metric_bounds.json` | Kết quả chứng minh khi chạy script Python |

Một suite riêng sinh báo cáo với prefix tên suite thay cho `regression`.
Log có tên riêng theo mode/suite; chạy lại cùng mode/suite sẽ ghi đè log và
waveform tương ứng. `make report` chỉ báo dữ liệu UCDB đang có; dùng
`make coverage` để chạy mới và áp dụng strict gate.

Top tổng hợp là `viterbi_top`. Các con số thời gian trên là mô phỏng chức năng;
tần số thực cần báo cáo timing từ flow tổng hợp/triển khai.
