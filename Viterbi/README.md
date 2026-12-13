# Bộ giải mã Viterbi K=3

Thiết kế bộ giải mã Viterbi hard-decision cho mã chập **K=3, tỷ lệ 1/2,
đa thức sinh (7,5) hệ bát phân**. Mỗi khung nhận 16 bit mã hóa và trả 8 bit
thông tin. RTL dùng Verilog; bộ kiểm chứng chính dùng SystemVerilog tại
[`tb/tb_ver1`](tb/tb_ver1/).

Luồng chạy test hiện tại là **QuestaSim + GNU Make**, với hai file điều khiển
[`sim/Makefile`](sim/Makefile) và [`sim/run.do`](sim/run.do).

## 1. Chạy nhanh

Mở terminal PowerShell và chuyển vào thư mục `sim`:

```powershell
cd "..\VLSI\Viterbi\sim"
```

Cần QuestaSim hỗ trợ SystemVerilog và GNU Make. Nếu máy có `mingw32-make`
nhưng chưa có lệnh `make`, đặt alias trong terminal hiện tại:

```powershell
Set-Alias -Name make -Value mingw32-make
```

Chạy toàn bộ các nhóm test trong vplan:

```powershell
make sim
```

Chạy riêng bộ dữ liệu golden:

```powershell
make golden
```

Mở GUI cho test top:

```powershell
make gui
```

Sau khi GUI mở, gõ `run -all` trong Transcript hoặc dùng nút Run All để chạy.
Để mở GUI và chạy ngay:

```powershell
make gui SUITE=top RUN=1
```

Nếu `vsim` chưa có trong PATH, truyền đường dẫn chương trình:

```powershell
make sim VSIM=C:/questasim64_10.2c/win64/vsim.exe
```

Nếu đường dẫn công cụ có dấu cách, đặt toàn bộ đối số `VSIM=...` trong dấu nháy.
Alias `make` chỉ tồn tại trong phiên PowerShell đã đặt alias; có thể thay
`make` bằng `mingw32-make` trong tất cả các lệnh dưới đây.

## 2. Cấu trúc project

Các đường dẫn trong bảng được tính từ thư mục `Viterbi` chứa README này.

| Đường dẫn | Nội dung |
|---|---|
| `src/` | Sáu module RTL của bộ giải mã |
| `src/files.f` | Danh sách file RTL, đường dẫn tương đối từ gốc project |
| `tb/tb_ver1/` | Các unit test, test top, checker và mô hình tham chiếu đang sử dụng |
| `tb/golden_inout/` | Hai file đầu vào và kết quả kỳ vọng cho test golden |
| `sim/Makefile` | Các lệnh chọn chế độ, suite, seed và đường dẫn dữ liệu |
| `sim/run.do` | Biên dịch, load testbench, thiết lập waveform và kiểm tra kết thúc |
| `sim/build/` | Thư viện mô phỏng, log và waveform được tạo khi chạy |
| `constraints/viterbi_top.sdc` | Ràng buộc clock mục tiêu 5 ns |
| `Specification/` | Đặc tả LaTeX, bản PDF và hình minh họa |
| `docs/` | Tài liệu yêu cầu và tài liệu học phần |
| `reference/` | Mã và tài liệu tham khảo |


## 3. Các lệnh Make

Chạy các lệnh này khi terminal đang ở `Viterbi/sim`.

| Lệnh | Chức năng |
|---|---|
| `make` hoặc `make sim` | Biên dịch và chạy lần lượt năm suite vplan trên console |
| `make sim SUITE=top` | Chỉ chạy suite top trên console |
| `make gui` | Mở GUI cho suite top, dừng tại 0 ns sau bước khởi tạo |
| `make gui SUITE=acs` | Mở GUI cho unit test ACS |
| `make gui SUITE=golden RUN=1` | Mở GUI và chạy ngay test golden |
| `make compile` | Chỉ biên dịch; không chạy mô phỏng |
| `make golden` | Lệnh ngắn để chạy test file golden trên console |
| `make clean` | Xóa `sim/build`; đóng mô phỏng đang dùng thư mục này trước khi chạy |
| `make help` | In hướng dẫn lệnh |

Các lệnh ngắn `make bmu`, `make acs`, `make acsu`, `make best`, `make top`
đều chạy suite tương ứng trên console.

### Chọn suite

| `SUITE` | Module testbench | Phạm vi |
|---|---|---|
| `bmu` | `tb_viterbi_branch_metrics` | TC01–TC02: Hamming distance và đối xứng |
| `acs` | `tb_viterbi_acs` | TC03–TC06: chọn đường, hòa, bão hòa, infinity |
| `acsu` | `tb_viterbi_acs_unit` | TC07–TC09: nối trellis, chuỗi ba symbol, 1.000 bộ metric ngẫu nhiên |
| `best` | `tb_viterbi_best_state` | TC10–TC11: minimum duy nhất và các nhóm hòa |
| `top` | `tb_viterbi_env` | TC12–TC24: controller, giao tiếp, traceback và giải mã 256 byte sạch |
| `golden` | `tb_viterbi_golden` | Đọc dữ liệu và kết quả kỳ vọng từ hai file golden |
| `all` | Chạy lần lượt `bmu`, `acs`, `acsu`, `best`, `top` | TC01–TC24; không tự chạy golden |

Console mặc định chọn `all`. GUI mặc định chọn `top` và mỗi lần chỉ load một
suite; `make gui SUITE=all` không được hỗ trợ.

Ví dụ chọn seed để tái lập phần sinh metric ngẫu nhiên trong suite `acsu`:

```powershell
make sim SUITE=acsu SEED=24680
```

Seed mặc định là `12345`. `RUN=0` là mặc định trong GUI; `RUN=1` yêu cầu
script chạy ngay sau khi load. Console luôn chạy test, không phụ thuộc `RUN`.

### Khi sử dụng GUI

Sau khi biên dịch thành công, script load testbench, thêm waveform và thực hiện
`run 0 ns`. Các khối `initial` được khởi tạo nhưng test chưa chạy qua các chu kỳ
clock. Có thể điều khiển từ Transcript:

```tcl
run 100 ns
run -all
```

GUI được giữ lại sau khi test hoàn tất. Với suite top và golden, waveform chia
thành Interface, Decode, Traceback và Test status. Golden có thêm nhóm Golden
comparison; unit test hiển thị các cổng DUT.

`SUITE=top` chạy tất cả TC12–TC24 theo thứ tự. Hiện chưa có tham số chọn riêng
một TC trong suite này. Nếu bố cục cửa sổ bị thay đổi, dùng **Layout → Reset**.

## 4. Testbench chính: tb_ver1

| File trong `tb/tb_ver1` | Vai trò |
|---|---|
| `tb_viterbi_branch_metrics.sv` | Unit test BMU |
| `tb_viterbi_acs.sv` | Unit test ACS |
| `tb_viterbi_acs_unit.sv` | Unit test bốn ACS ghép theo trellis |
| `tb_viterbi_best_state.sv` | Unit test chọn trạng thái cuối |
| `tb_viterbi_env.sv` | Test top, instantiate `viterbi_top`, phát stimulus bằng task |
| `viterbi_control_checks.svh` | Các task quan sát nội bộ controller; được include trong test top |
| `viterbi_env_pkg.sv` | Hàm expected, encoder, decoder tham chiếu và scoreboard |
| `viterbi_if.sv` | Gom các tín hiệu giao tiếp top |
| `tb_viterbi_golden.sv` | Test top riêng dùng file golden |

Test top dùng các task trong khối `initial`. `send_frame()` thực hiện việc
gửi khung, kiểm khởi tạo và so sánh từng bước decode/traceback. Checker đọc
`dut.control` để đối chiếu metric, survivor memory, state và bit khôi phục.
Giá trị kỳ vọng từng bước được tính bằng mô hình chuyển trạng thái trong package.

| TC | Task trong `tb_viterbi_env.sv` | Nội dung |
|---|---|---|
| 12 | `test_reset_idle()` | Reset khi IDLE, kể cả khi enable cao |
| 13 | `test_reset_during_processing()` | Reset trong DECODE/SELECT/TRACEBACK, chờ 20 chu kỳ và kiểm frame phục hồi |
| 14 | `test_frame_acceptance()` | Điều kiện nhận và khởi tạo khung |
| 15 | `test_input_latching()` | Đổi bus sau khi nhận để kiểm dữ liệu đã chốt |
| 16 | `test_ignore_busy_enable()` | Chèn enable tại từng cạnh N+1 đến N+17 |
| 17 | `test_held_enable()` | Giữ enable, nhận frame sau tại N+18 |
| 18 | `test_decode_steps()` | Đối chiếu đủ tám lần xử lý symbol và ghi survivor |
| 19 | `test_final_state_selection()` | Frame `4027`, chọn state `01` tại N+9 |
| 20 | `test_traceback_steps()` | Đối chiếu từng bước truy vết |
| 21 | `test_completion_timing()` | Đủ tám bit, đúng latency và xung done |
| 22 | `test_output_retention()` | Giữ kết quả khi chờ và xử lý frame tiếp theo |
| 23 | `test_known_vectors()` | Các vector bất đối xứng kiểm thứ tự bit |
| 24 | `test_all_clean_messages()` | Quét 256 byte sạch, so trực tiếp với byte gốc |

Decoder tham chiếu tìm kiếm toàn bộ 256 codeword để chọn khoảng cách Hamming
nhỏ nhất. Nếu nhiều bản tin đồng hạng, chọn bản tin có giá trị đảo thứ tự tám bit
nhỏ nhất, tương ứng quy tắc hòa của RTL. Scoreboard so byte trả về với kết quả này.

## 5. Chạy test golden

Quy ước tên file hiện tại:

| File | Nội dung |
|---|---|
| `tb/golden_inout/input.txt` | Khung đầu vào DUT, mỗi từ đúng **16 ký tự nhị phân** |
| `tb/golden_inout/output.txt` | Byte đầu ra kỳ vọng tương ứng, mỗi từ đúng **8 ký tự nhị phân** |

Từ thứ N của `input.txt` ghép với từ thứ N của `output.txt`. Hai file hiện có
1.025 cặp; testbench đọc đến EOF, không hardcode số lượng. Cho phép khoảng trắng
và dòng trống, nhưng không chấp nhận comment, tiền tố `0b`/`0x` hoặc ký tự ngoài
`0` và `1`. File rỗng, sai độ rộng hoặc khác số vector đều làm test thất bại.

```powershell
make golden
make gui SUITE=golden RUN=1
```

Đổi thư mục golden hoặc chỉ định hai file khác:

```powershell
make golden "GOLDEN_DIR=E:/another folder/golden_inout"
make golden "GOLDEN_INPUT=E:/data/rx.txt" "GOLDEN_OUTPUT=E:/data/expected.txt"
```

Test golden lấy expected trực tiếp từ file output, không dùng reference decoder
để quyết định PASS. Mỗi frame kiểm không có done sớm, done tại N+17, byte đúng,
xung done một chu kỳ và output giữ nguyên tại N+18. Khi mismatch, log ghi số
vector, frame vào, expected và actual. Tiến độ được in sau mỗi 100 vector.

## 6. Flow chạy và kết quả

`Makefile` truyền mode, suite, seed và các đường dẫn sang `run.do`. Script xác
định đường dẫn tuyệt đối, tạo lại thư viện `work`, biên dịch các source, rồi load
đúng module testbench. Testbench mới là nơi phát stimulus và kiểm tra DUT.

Sau `run -all`, runner kiểm cờ `test_passed`. Cờ chỉ được chấp nhận khi có giá
trị một bit xác định bằng 1, kể cả dạng hiển thị `1'b1`. Test chưa hoàn tất hoặc
có lỗi sẽ làm lệnh console trả mã lỗi khác 0. GUI giữ cửa sổ để debug khi macro dừng.

| File được tạo | Nội dung |
|---|---|
| `sim/build/work/` | Thư viện RTL và testbench đã biên dịch |
| `sim/build/sim_transcript.log` | Log compile và chạy console; lần chạy sau có thể ghi đè |
| `sim/build/gui_transcript.log` | Log phiên GUI |
| `sim/build/compile_transcript.log` | Log chế độ compile-only |
| `sim/build/<suite>.wlf` | Waveform của suite đã load; ví dụ `top.wlf`, `golden.wlf` |

Thông báo có dạng `[TC01] PASS`, `[TC24] PASS`, `TOP PASS` hoặc `GOLDEN PASS`.
Đây là kết quả chỉ được in khi test chạy đến cuối các kiểm tra tương ứng.
`plan_tests_passed` đếm mục vplan; `checked_frames` đếm frame, không phải số TC.
Các kết quả này không thay thế báo cáo code coverage hay functional coverage.

Nếu cần giữ log cũ, sao chép log trước lần chạy tiếp theo. Đóng phiên Questa đang
dùng `build` trước khi chạy `make clean` hoặc khởi động một lần build mới.

## 7. Cấu hình và giao tiếp RTL

| Thuộc tính | Giá trị |
|---|---|
| Constraint length | K=3, hai bit nhớ |
| Số trạng thái | 4: `00`, `01`, `10`, `11` |
| Đa thức sinh | `v1=u XOR a XOR b`, `v2=u XOR b` |
| Trạng thái | Hiện tại `{a,b}`, tiếp theo `{u,a}` |
| Khởi đầu mỗi khung | State `00`, metric `(0,31,31,31)` theo thứ tự state `00,01,10,11` |
| Độ dài khung | Tám symbol, không yêu cầu tail bit |
| Metric | Năm bit; 31 là infinity; cộng bão hòa ở 31 |
| Survivor memory | Tám entry × bốn bit quyết định |
| Khi hai predecessor hòa | Chọn predecessor có older bit bằng 0 |
| Chọn state cuối | Minimum metric; nếu hòa chọn mã state nhỏ hơn |

Bus metric đóng gói `{PM11, PM10, PM01, PM00}`; state `00` ở `[4:0]`.
Symbol được đọc từ `input_data[15:14]` đến `[1:0]`, với cặp bit `{v1,v2}`.
Bit thông tin đầu tiên theo thời gian nằm ở `output_data[7]`.

| Cổng top | Chức năng |
|---|---|
| `clk` | Clock cạnh lên |
| `rstn` | Reset bất đồng bộ, tích cực mức thấp |
| `viterbi_enable` | Yêu cầu nhận khung tại cạnh lên khi controller ở IDLE |
| `input_data[15:0]` | Toàn bộ frame, chốt một lần khi nhận |
| `output_data[7:0]` | Byte kết quả, giữ đến completion tiếp theo hoặc reset |
| `output_done` | Xung một chu kỳ khi kết quả hoàn tất |

Enable trong lúc bận bị bỏ qua, không được lưu chờ. Reset hủy frame đang xử lý
và xóa output. Nếu giữ enable cao, frame tiếp theo được nhận tại cạnh ngay sau
completion. Top không có cổng busy; bên gửi phải tuân theo giao thức này.

| Cạnh, tính từ lần nhận N | Công việc |
|---|---|
| N | Chốt frame và khởi tạo metric |
| N+1…N+8 | Tính metric và lưu survivor cho tám symbol |
| N+9 | Chọn trạng thái cuối |
| N+10…N+17 | Truy vết tám bước; trả kết quả tại N+17 |
| N+18 | Có thể nhận khung kế tiếp |

Testbench top dùng clock 5 ns: latency theo giao thức là 85 ns, khoảng cách nhận
khung tối thiểu là 90 ns. Đây là thời gian mô phỏng chức năng; tần số thực tế cần
được xác nhận bằng phân tích timing trên công nghệ mục tiêu.

| Module RTL | Vai trò |
|---|---|
| `viterbi_top` | Kết nối các khối con |
| `viterbi_control` | FSM, thanh ghi frame/metric, survivor memory và traceback |
| `viterbi_branch_metrics` | Bốn khoảng cách Hamming dùng chung |
| `viterbi_acs` | Cộng, bão hòa, so sánh và chọn một predecessor |
| `viterbi_acs_unit` | Bốn ACS nối theo trellis |
| `viterbi_best_state` | Chọn state có metric nhỏ nhất |

Các vector chuẩn: `D917 → EC`, `E2F8 → A5`, `035F → 19`, `EF5C → 98`.
`output_done` báo kết quả đã sẵn sàng, không đảm bảo mọi mẫu lỗi kênh đều được sửa
về byte gốc.

## 8. Tổng hợp và tài liệu

Top tổng hợp là `viterbi_top`. Khi tổng hợp, chỉ dùng RTL trong `src/`; không nạp
testbench. [constraints/viterbi_top.sdc](constraints/viterbi_top.sdc) đặt clock mục
tiêu 5 ns; cần bổ sung các ràng buộc I/O và điều kiện công nghệ của flow thực tế.
Tần số, diện tích và công suất phải được xác nhận bằng báo cáo của flow tổng hợp
và triển khai tương ứng, không suy ra từ việc testbench PASS.

Tham khảo [docs/Requirements.pdf](docs/Requirements.pdf),
[Specification/main.tex](Specification/main.tex) và các hình trong `Specification/Images/`.
