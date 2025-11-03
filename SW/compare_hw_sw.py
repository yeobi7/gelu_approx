import numpy as np
import torch

from gelu_approx import QuantApproxGELU 

# --- 설정 ---
VECTOR_SIZE = 128
INPUT_FILENAME = "/home/yeobi/github/gelu_approx/SW/input_vector.mem"      # 1단계에서 생성한 입력 파일
HW_OUTPUT_FILENAME = "/home/yeobi/github/gelu_approx/HW/hw_output.mem"   # Verilog 시뮬레이션 결과 파일
TOLERANCE = 1                          # 오차 허용 범위 (SW결과와 HW결과의 차이가 이 값 이하면 성공)

def read_vector_from_file(filename):
    """Verilog 16진수 출력 파일을 읽어 부호 있는 정수 배열로 변환합니다."""
    values = []
    with open(filename, 'r') as f:
        for line in f:
            val_unsigned = int(line.strip(), 16)
            # 8비트 2의 보수를 부호 있는 정수로 변환
            if val_unsigned > 127:
                val_signed = val_unsigned - 256
            else:
                val_signed = val_unsigned
            values.append(val_signed)
    return np.array(values, dtype=np.int8)

if __name__ == "__main__":
    print("--- 2. HW vs SW 결과 비교 시작 ---")
    
    # 1. 시뮬레이션에 사용된 입력 벡터와 HW 결과 벡터를 파일에서 읽기
    print(f"'{INPUT_FILENAME}' 와 '{HW_OUTPUT_FILENAME}' 파일을 읽는 중...")
    input_vector = read_vector_from_file(INPUT_FILENAME)
    hw_result_vector = read_vector_from_file(HW_OUTPUT_FILENAME)
    print("파일 읽기 완료.")

    # 2. SW 모델 실행하여 "정답(Golden)" 결과 생성
    print("PyTorch SW 모델을 실행하여 Golden 벡터를 생성하는 중...")
    input_tensor = torch.from_numpy(input_vector).to(torch.float32)
    
    act_model = QuantApproxGELU()
    # SW 모델의 최종 정수 결과를 추출
    scale_in = (input_tensor.abs().max() / 127.0) if input_tensor.abs().max() > 0 else 1.0
    x_int = torch.round(input_tensor / scale_in).clamp(-127.0, 127.0)
    x_q = x_int * scale_in
    z = x_q * act_model.inv_sqrt2
    x_clip = torch.clamp(torch.abs(z), max=-act_model.b)
    l_erf = torch.sign(z) * act_model.delta1 * (act_model.a * (x_clip + act_model.b)**2 + 1)
    y = x_q * 0.5 * (1 + l_erf)
    scale_out = (y.abs().max() / 127.0) if y.abs().max() > 0 else 1.0
    sw_result_tensor = torch.round(y / scale_out).clamp(-127.0, 127.0)
    sw_result_vector = sw_result_tensor.detach().numpy().astype(np.int8)
    print("SW 모델 실행 완료.")

    # 3. 결과 비교
    print(f"\n--- HW vs SW 상세 비교 (오차 허용: {TOLERANCE}) ---")
    print(f"{'Index':<8} | {'HW Result':<12} | {'SW Result':<12} | {'Diff':<8} | {'Status':<8}")
    print("-" * 60)
    
    error_count = 0
    diffs = np.abs(hw_result_vector.astype(np.int16) - sw_result_vector.astype(np.int16))
    
    for i in range(VECTOR_SIZE):
        status = "✅"
        if diffs[i] > TOLERANCE:
            error_count += 1
            status = "❌ ERROR"
        
        # [수정] 모든 결과를 표 형태로 출력합니다.
        print(f"{i:<8} | {hw_result_vector[i]:<12} | {sw_result_vector[i]:<12} | {diffs[i]:<8} | {status:<8}")

    # 4. 최종 리포트 출력
    print("\n--- 최종 검증 결과 ---")
    if error_count == 0:
        print("✅✅✅ 테스트 통과 (TEST PASSED) ✅✅✅")
        print("모든 HW 결과가 허용 오차 범위 내에서 SW 결과와 일치합니다.")
    else:
        print("❌❌❌ 테스트 실패 (TEST FAILED) ❌❌❌")
        print(f"총 {error_count}개의 결과가 허용 오차 범위를 벗어났습니다.")
    print("----------------------")