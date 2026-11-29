import { defineConfig } from 'vitest/config';

// 작성: 2026-11-29 16:57 · 박건준
// 목적: functions 테스트 설정. 에뮬레이터 테스트는 같은 Firestore를 쓰므로
//       파일을 하나씩 차례로 돌린다.
export default defineConfig({
  test: {
    include: ['test/**/*.test.ts'],
    fileParallelism: false,
    testTimeout: 20000,
  },
});
