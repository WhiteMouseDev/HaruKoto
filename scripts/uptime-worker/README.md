# 하루코토 API 상태 감시

Cloudflare Worker `harukoto-api-uptime`이 2분마다 서울 Cloud Run 운영 API의 `/health`를 조회합니다. HTTP 200과 `{"status":"ok"}`가 함께 오면 정상으로 판정합니다. 503, 타임아웃, 연결 실패, 잘못된 상태 응답이 두 번 연속 발생하면 비공개 Discord `#하루코토-운영`에 장애 알림을 보냅니다. 장애 뒤 첫 정상 응답에서 복구 알림을 보냅니다.

SQLite Durable Object는 마지막 점검 시각과 알림 상태를 저장합니다. 같은 예약 실행이 중복 도착하면 건너뛰고, Discord 전송에 실패하면 다음 점검에서 재시도합니다. Discord가 메시지를 저장한 뒤 확인 응답이 유실되면 재시도로 같은 알림이 다시 표시될 수 있습니다.

## 503·복구 알림 검증

Node.js 22를 사용합니다. 저장소 루트에서 `pnpm --dir scripts/uptime-worker test`를 실행하면 격리된 로컬 HTTP 서버로 연속 실패, 중복 예약, 복구, 전송 실패 재시도와 타임아웃을 확인할 수 있습니다. PR의 전용 CI도 이 명령과 같은 테스트를 실행합니다.

실제 Discord 수신까지 확인할 때는 다음 순서로 진행합니다.

1. 비공개 운영 채널의 ID를 `DISCORD_CHANNEL_ID`에 지정합니다. 같은 채널의 웹훅 URL을 비밀 관리 도구로 `DISCORD_WEBHOOK_URL`에 주입합니다. 접근을 제한한 비밀 파일에서 표준 입력으로 전달하는 방식도 사용할 수 있습니다.
2. `pnpm --dir scripts/uptime-worker verify:discord`를 실행합니다. 표준 입력을 사용한다면 `pnpm --dir scripts/uptime-worker verify:discord < "$WEBHOOK_SECRET_FILE"`로 실행합니다. 스크립트는 Discord에서 웹훅의 대상 채널을 먼저 확인합니다.
3. 로컬 서버의 응답 순서 `503 → 503 → 503 → 200 → 200`을 확인합니다. 두 번째 503에서 `[테스트] 하루코토 API 장애 감지` 한 건과 첫 200에서 `[테스트] 하루코토 API 정상 응답 확인` 한 건이 생성돼야 합니다. 나머지 응답에서 `messages`는 비어 있어야 합니다.
4. 출력된 `channelId`와 두 `id`를 실제 Discord 메시지와 대조합니다. 이 절차의 503과 200은 로컬 테스트 서버가 반환합니다.

## 운영 배포와 확인

1. `wrangler.toml`의 운영 헬스 체크 주소, `*/2 * * * *` 일정, SQLite Durable Object 바인딩을 확인합니다. Cloudflare에서 기존 `harukoto-api-uptime` 리소스를 관리하는 계정을 사용합니다.
2. `scripts/uptime-worker`에서 `pnpm dlx wrangler@4.151.1 deploy --dry-run`으로 배포물을 확인합니다.
3. 웹훅 URL을 Worker 비밀값 `DISCORD_WEBHOOK_URL`로 공급합니다. 새 Worker에 배포와 함께 설정할 때는 접근을 제한한 저장소 외부 JSON 파일을 `pnpm dlx wrangler@4.151.1 deploy --secrets-file "$HARUKOTO_UPTIME_SECRETS_FILE"`에 전달합니다. JSON에는 `DISCORD_WEBHOOK_URL` 키가 있어야 합니다. 검증 후 임시 비밀 파일을 제거합니다. [Cloudflare 비밀값 문서](https://developers.cloudflare.com/workers/configuration/secrets/)
4. Cloudflare의 Triggers 설정에서 예약이 2분 간격인지 확인합니다. 이어서 `pnpm dlx wrangler@4.151.1 tail harukoto-api-uptime --format pretty`로 예약 실행의 `healthy: true`, `reason: 'HTTP 200'`, `messages: []`를 확인합니다. 새 예약은 반영에 최대 15분 걸릴 수 있습니다. [Cloudflare Cron Triggers](https://developers.cloudflare.com/workers/configuration/cron-triggers/)

2026년 12월 29일 운영 적용 시 로컬 테스트 서버로 Discord 장애·복구 메시지 각 한 건을 실제 수신했습니다. 같은 날 14:22 KST에 운영 예약 실행이 HTTP 200으로 완료된 것도 확인했습니다.
