import { ApiError, GoogleGenAI } from '@google/genai';
import { logger } from 'firebase-functions/v2';
import { AI_TIMEOUT_MS } from '../core/limits';

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 클래스: AiUsage
 * 목적: AI 호출 한 번의 토큰 사용량(숫자만).
 */
export interface AiUsage {
  promptTokens: number;
  outputTokens: number;
  totalTokens: number;
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 클래스: AiResult
 * 목적: 생성 결과. `sources`는 Google Search grounding 출처 주소다.
 */
export interface AiResult {
  text: string;
  sources: string[];
  usage: AiUsage;
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 수정: 2026-11-30 21:22 · 박건준
 * 클래스: AiClient
 * 목적: 서버가 쓰는 AI 기능. 테스트에서는 가짜로 바꾼다.
 *       - searchText: Google Search grounding으로 글을 만든다(출처 주소 포함)
 *       - json: JSON 스키마로만 만든다(검색 없음)
 *       - embed: 임베딩 벡터를 만든다. 저장할 글은 RETRIEVAL_DOCUMENT(기본),
 *         검색 질의는 RETRIEVAL_QUERY
 */
export interface AiClient {
  searchText(model: string, prompt: string): Promise<AiResult>;
  json(model: string, prompt: string, schema: object): Promise<AiResult>;
  embed(model: string, text: string, dimensions: number, taskType?: EmbedTask): Promise<number[]>;
}

/**
 * 작성: 2026-11-30 21:20 · 박건준
 * 변수: EmbedTask
 * 목적: 임베딩 작업 종류. 저장하는 글과 검색 질의를 나눠 만든다.
 * 근거: 기획 — 최종기획서 5장 RAG "RETRIEVAL_DOCUMENT / RETRIEVAL_QUERY"
 */
export type EmbedTask = 'RETRIEVAL_DOCUMENT' | 'RETRIEVAL_QUERY';

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 클래스: AiError
 * 목적: AI 호출 실패. `kind`로 원인을 나눈다.
 *       - timeout: 시간 초과
 *       - quota: 할당량·요청 한도(429)
 *       - unsupported: 요청 조합을 모델이 받지 않음(400)
 *       - failed: 그 밖
 */
export class AiError extends Error {
  /**
   * 작성: 2026-11-30 14:57 · 박건준
   * 함수: constructor
   * 목적: 오류를 만든다.
   * 인자: kind — 원인
   *       status — HTTP 상태(있으면)
   */
  constructor(readonly kind: 'timeout' | 'quota' | 'unsupported' | 'failed', readonly status?: number) {
    super(`AI 호출 실패(${kind}${status ? ` ${status}` : ''})`);
    this.name = 'AiError';
  }
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: toAiError
 * 목적: SDK 오류를 `AiError`로 바꾼다.
 * 인자: error — 받은 오류
 * 반환: 바꾼 오류
 */
export function toAiError(error: unknown): AiError {
  if (error instanceof AiError) return error;
  if (error instanceof ApiError) {
    if (error.status === 429) return new AiError('quota', 429);
    if (error.status === 408 || error.status === 504) return new AiError('timeout', error.status);
    if (error.status === 400) return new AiError('unsupported', 400);
    return new AiError('failed', error.status);
  }
  if (error instanceof Error && (error.name === 'AbortError' || error.name === 'TimeoutError' ||
      /timed? ?out/i.test(error.message))) {
    return new AiError('timeout');
  }
  return new AiError('failed');
}

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 함수: logUsage
 * 목적: 토큰 사용량을 숫자만 로그로 남긴다(입력·출력 글은 남기지 않는다).
 * 인자: model — 모델 이름
 *       purpose — 호출 목적
 *       usage — 사용량
 */
function logUsage(model: string, purpose: string, usage: AiUsage): void {
  logger.info('ai usage', { model, purpose, ...usage });
}

/**
 * 작성: 2026-11-30 19:00 · 박건준
 * 변수: AI_RETRY
 * 목적: AI 호출 재시도 설정. 최대 3번(처음 포함), 1초부터 최대 4초 간격.
 *       408·429·5xx에 더해 403도 다시 부른다.
 * 근거: 미확인 — 결제 계정 정식 전환(2026-11-30) 뒤에도 Vertex AI가
 *       "eligible paid billing account" 403을 6번 중 1번꼴로 돌려줬다.
 *       전환이 다 퍼지면 403은 빼도 된다(07 보고서 0장)
 */
const AI_RETRY = { attempts: 3, initialDelay: 1, maxDelay: 4, httpStatusCodes: [403, 408, 429, 500, 502, 503, 504] };

/**
 * 작성: 2026-11-30 14:57 · 박건준
 * 수정: 2026-11-30 21:22 · 박건준
 * 함수: vertexClient
 * 목적: Vertex AI(Agent Platform) 방식의 `@google/genai` 클라이언트로
 *       `AiClient`를 만든다. 인증은 함수의 서비스 계정(ADC), 위치는
 *       `global`, 호출마다 시간 제한 90초, 실패하면 `AI_RETRY`대로 다시
 *       부른다.
 * 인자: project — Google Cloud 프로젝트 id. 없으면 실행 환경 값
 * 반환: AI 클라이언트
 * 근거: 기획 — 06단계 결정 "`@google/genai`를 Vertex AI 방식으로, 위치 global"
 */
export function vertexClient(project = process.env.GCLOUD_PROJECT ?? process.env.GOOGLE_CLOUD_PROJECT): AiClient {
  const ai = new GoogleGenAI({ vertexai: true, project, location: 'global',
    httpOptions: { timeout: AI_TIMEOUT_MS, retryOptions: AI_RETRY } });

  /** 생성 요청 하나를 보내고 글·출처·사용량을 꺼낸다 */
  async function generate(model: string, prompt: string, purpose: string,
      config: Record<string, unknown>): Promise<AiResult> {
    try {
      // → 외부 API: Vertex AI Gemini
      const response = await ai.models.generateContent({ model, contents: prompt, config });
      const meta = response.usageMetadata;
      const usage: AiUsage = {
        promptTokens: meta?.promptTokenCount ?? 0,
        outputTokens: meta?.candidatesTokenCount ?? 0,
        totalTokens: meta?.totalTokenCount ?? 0,
      };
      logUsage(model, purpose, usage);
      const chunks = response.candidates?.[0]?.groundingMetadata?.groundingChunks ?? [];
      const sources = [...new Set(chunks.map((c) => c.web?.uri).filter((u): u is string => !!u))].slice(0, 5);
      return { text: response.text ?? '', sources, usage };
    } catch (error) {
      throw toAiError(error);
    }
  }

  return {
    searchText: (model, prompt) => generate(model, prompt, 'search',
      { tools: [{ googleSearch: {} }], temperature: 0.2 }),
    json: (model, prompt, schema) => generate(model, prompt, 'json',
      { responseMimeType: 'application/json', responseJsonSchema: schema, temperature: 0.2 }),
    embed: async (model, text, dimensions, taskType = 'RETRIEVAL_DOCUMENT') => {
      try {
        // → 외부 API: Vertex AI 임베딩
        const response = await ai.models.embedContent({ model, contents: text,
          config: { taskType, outputDimensionality: dimensions } });
        const values = response.embeddings?.[0]?.values ?? [];
        logger.info('ai usage', { model, purpose: 'embedding', taskType, dimensions: values.length });
        if (values.length !== dimensions) throw new AiError('failed');
        return values;
      } catch (error) {
        throw toAiError(error);
      }
    },
  };
}
