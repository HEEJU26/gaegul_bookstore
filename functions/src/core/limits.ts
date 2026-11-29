/**
 * 작성: 2026-11-29 16:57 · 박건준
 * 변수: REGION, MAX_INSTANCES
 * 목적: 모든 함수의 기본 리전과 인스턴스 상한. 함수마다 더 낮출 수 있다.
 * 근거: 기획 — 05단계 결정 "리전 asia-northeast3, maxInstances 10"
 */
export const REGION = 'asia-northeast3'; // 서울
export const MAX_INSTANCES = 10; // 함수 하나의 동시 인스턴스 상한
