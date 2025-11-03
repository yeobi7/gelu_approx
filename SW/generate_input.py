import numpy as np

VECTOR_SIZE = 128
OUTPUT_FILENAME = "input_vector.txt"

def write_vector_to_file(filename, vector):
    with open(filename, 'w') as f:
        for val in vector:
            value_int = int(val)
            
            # 음수인 경우, 8비트 2의 보수에 해당하는 양수 값으로 변환
            # (예: -1 -> 255, -2 -> 254)
            if value_int < 0:
                value_int += 256
            
            hex_val = format(value_int, '02x')
            f.write(hex_val + '\n')

if __name__ == "__main__":
    print(f"--- 1. 입력 벡터 생성 시작 ---")
    
    input_vector = np.random.randint(-128, 128, size=VECTOR_SIZE, dtype=np.int8)

    write_vector_to_file(OUTPUT_FILENAME, input_vector)

    print(f"'{OUTPUT_FILENAME}' 파일이 성공적으로 생성되었습니다.")
