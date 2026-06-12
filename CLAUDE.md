# LiveView Grid 프로젝트 가이드

## 기술 스택
- Language: Elixir
- Framework: Phoenix
- Frontend: Phoenix LiveView + TailwindCSS
- Database: PostgreSQL + Ecto
- 패키지 매니저: Mix + Hex

## 프로젝트 구조
```
liveview_grid/
├── lib/
│   ├── liveview_grid/                    # 비즈니스 로직
│   │   ├── grid.ex                       # Grid 상태 관리 핵심 (805줄)
│   │   ├── formatter.ex                  # 셀 값 포맷터
│   │   ├── export.ex                     # Excel/CSV 내보내기
│   │   ├── renderers.ex                  # 커스텀 렌더러 (badge, link, progress)
│   │   ├── data_source.ex                # DataSource 추상화
│   │   ├── data_source/
│   │   │   ├── ecto.ex                   # Ecto DB 어댑터
│   │   │   ├── rest.ex                   # REST API 어댑터
│   │   │   ├── graphql.ex                # GraphQL 어댑터 (v1.0)
│   │   │   └── in_memory.ex              # InMemory 어댑터
│   │   └── operations/
│   │       ├── sorting.ex                # 정렬 (null 처리 포함)
│   │       ├── filter.ex                 # 필터 (컬럼/전체/고급)
│   │       ├── pagination.ex             # 페이지네이션
│   │       ├── grouping.ex               # 그룹핑 + 집계
│   │       ├── tree.ex                   # Tree Grid
│   │       └── pivot.ex                  # Pivot Table
│   ├── liveview_grid_web/                # 웹 레이어
│   │   ├── components/
│   │   │   └── grid_component.ex         # Grid LiveComponent (2,303줄 ⚠️)
│   │   ├── live/
│   │   │   ├── demo_live.ex              # InMemory 데모
│   │   │   ├── dbms_demo_live.ex         # DB 연동 데모
│   │   │   ├── api_demo_live.ex          # REST API 데모
│   │   │   ├── renderer_demo_live.ex     # 렌더러 데모
│   │   │   └── advanced_demo_live.ex     # 고급 기능 데모
│   │   └── router.ex
│   └── liveview_grid/
│       └── application.ex                # OTP Application
├── assets/
│   ├── js/app.js                         # JS Hooks (1,022줄)
│   └── css/liveview_grid.css             # Grid 스타일 (1,367줄)
├── test/                                 # 255개 테스트
├── config/
└── mix.exs
```

### ⚠️ 대형 파일 (리팩토링 대상)
- `grid_component.ex` (2,303줄) — 렌더링 + 이벤트 핸들러 + 헬퍼 전부 포함. 분할 필요
- `app.js` (1,022줄) — Hook 7개가 한 파일에 집중. 모듈 분리 검토

## 🔴 핵심 규칙 (항상 적용)
1. Phoenix Contexts 패턴 준수 — 웹 레이어에서 직접 Repo 호출 금지
2. Ecto Changeset으로만 데이터 유효성 검증 — 수동 검증 로직 금지
3. 패턴 매칭 우선 — if/else 중첩 대신 함수 클로즈, with, case 사용
4. 파이프 연산자(|>) 적극 활용 — 3단계 이상 중첩 함수 호출 금지
5. 기존 코드 삭제 전 반드시 영향 범위 확인 후 보고
6. dialyzer 타입스펙(@spec) 주요 공개 함수에 반드시 작성

## 📖 스킬 매뉴얼 (자동 참조)
작업 영역에 따라 아래 매뉴얼을 반드시 확인하세요:
- LiveView / 컴포넌트 작업 → `.claude/skills/liveview/INDEX.md` 먼저 읽기
- 컨텍스트 / Ecto / 비즈니스 로직 작업 → `.claude/skills/backend/INDEX.md` 먼저 읽기
- 공통 규칙 → `.claude/skills/common/` 하위 파일 참고

## 🔄 리팩토링 전용 규칙
- 한 번에 하나의 컨텍스트(Context)만 리팩토링할 것
- 리팩토링 전 기존 동작을 테스트로 먼저 고정할 것 (ExUnit)
- 기존 컨텍스트의 공개 API(함수 시그니처)는 가능한 유지할 것
- 변경 범위가 3개 모듈 이상이면 반드시 계획서부터 작성할 것
- 마이그레이션은 절대 수정 금지 — 새 마이그레이션으로만 변경

## ✅ Phase 2 (v0.9) 편집 고도화 검증 완료 (2026-03-19)

| ID | 기능명 | 코드 | 브라우저 | 비고 |
|----|--------|------|---------|------|
| F-935 | 정렬 시 null 처리 | ✅ `sorting.ex` split_with + nulls_position | ✅ 오름차순 정렬 확인 | `nulls: :last` 기본값 |
| F-902 | 행번호 컬럼 | ✅ `grid.ex` show_row_number | ✅ #1,2,3... 표시 | 51개 셀 (헤더+50행) |
| F-905 | Checkbox 컬럼 | ✅ `cell_checkbox_toggle` 이벤트 | ✅ 체크박스 50개 렌더링 | checked/unchecked 정상 |
| F-922 | 입력 제한 (정규식) | ✅ `cell-editor.js` RegExp + IME | ✅ 코드 완료 | 데모에서는 의도적 제거 (국제문자 허용) |
| F-920 | 행 단위 편집 모드 | ✅ `row_edit_start/save/cancel` | ✅ ✎ 버튼 50개 | Tab/Enter/Esc 지원 |
| F-700 | Undo/Redo | ✅ `undo/1`, `redo/1` (max 50) | ✅ ↩/↪ 버튼 + Ctrl+Z/Y | disabled 상태 관리 |

## ✅ 미구현 기능 검증 완료 (2026-03-19)

Plan 문서만 있던 9개 기능의 코드+브라우저 검증 결과. **전부 이미 구현됨.**

| 기능 | Plan | 코드 | 브라우저 | 비고 |
|------|------|------|---------|------|
| summary-row (F-950) | ✅ | ✅ `Grid.summary_data/1` + `has_summary?/1` | ✅ avg:40.96, count:50 | `Grouping.compute_aggregates` 재사용 |
| row-move (F-930) | ✅ | ✅ `Grid.move_row/3` + `RowReorder` JS Hook | ✅ 드래그핸들 50개, Hook 연결 | `grid_move_row` 이벤트 |
| wordwrap | ✅ | ✅ `wordwrap_class/1`, `wordwrap?/1` | ✅ `.lv-grid__cell-value--wordwrap` 적용 | `:char`, `:word` 모드 지원 |
| autofit-column-width | ✅ | ✅ `.lv-grid__body--autofit` CSS 클래스 | ✅ 코드 존재 | `autofit_type: :row` 옵션 |
| autofit-height | ✅ | ✅ `autofit_type: :none` 기본 옵션 | ✅ 코드 존재 | grid.ex default_options |
| dynamic-freeze | ✅ | ✅ `Grid.set_frozen_columns/2` + `handle_freeze_to_column` | ✅ API+이벤트 존재 | 토글 freeze/unfreeze |
| right-freeze | ✅ | ✅ `frozen_right_columns` 옵션 + CSS | ✅ `.lv-grid__cell--frozen-right` DOM 확인 | sticky 포지셔닝 |
| dbms-integration | ✅ | ✅ DataSource behaviour + 4개 어댑터 | N/A (DB 환경 필요) | InMemory/Ecto/REST/RawTable |
| v0.6-upgrade | ✅ | ✅ REST cursor pagination, Ecto QueryBuilder | N/A (DB 환경 필요) | PATCH/API key/streaming 부분 구현 |

## ✅ v0.9 기능 구현 (2026-03-19)

| 기능 | 상태 | 구현 내용 |
|------|------|----------|
| Column pinning UI | ✅ 신규 구현 | 컨텍스트 메뉴에 "📌 이 컬럼까지 고정" / "🔓 고정 해제" 추가 |
| Date Picker UI | ✅ 이미 구현 | `<input type="date">` 네이티브 피커 (`render_date_editor/4`) |
| Cell locking | ✅ 신규 구현 | `Grid.lock_cell/4`, `unlock_cell/3`, `cell_locked?/3` API + `state.locked_cells` |
| Cursor pagination | ✅ 신규 구현 | REST 어댑터 `state.pagination.cursor` 지원, `next_cursor_key` 응답 매핑 |
| Large dataset streaming | ✅ 신규 구현 | Ecto 어댑터 `stream_data/4` (`Repo.stream` max_rows: 500) |
| Multi-DB drivers | ✅ 신규 구현 | `postgrex`, `myxql`, `tds` optional deps + Ecto 어댑터 호환 |
| GraphQL data source | ✅ 신규 구현 | `DataSource.GraphQL` 어댑터 (Req 기반, query/mutation/cursor 지원) |

## ✅ v1.1 AG Grid Parity — Phase A (2026-03-20)

| 기능 | 상태 | 구현 내용 |
|------|------|----------|
| Status Bar | ✅ 신규 구현 | `.lv-grid__status-bar` (총 행수/선택/필터/변경/Range Summary) |
| Loading Overlay | ✅ 신규 구현 | `.lv-grid__overlay--loading` 스피너 + 텍스트 |
| Empty State Overlay | ✅ 신규 구현 | `.lv-grid__overlay--empty` 아이콘 + 메시지 |
| Cell Flashing | ✅ 신규 구현 | CSS `@keyframes` flash-up/down/changed (값 변경 하이라이트) |
| Row Animation | ✅ 신규 구현 | CSS `@keyframes` row-enter/leave (행 추가/삭제 애니메이션) |
| Quick Filter | ✅ 이미 구현 | `global_search` UI + 5개 어댑터 전부 지원 |
| Full-width Row | ✅ 신규 구현 | `Grid.set_full_width_row/3` API + `.lv-grid__row--full-width` CSS |

## ✅ v1.2 AG Grid Parity Phase B — 필터 고도화 (2026-03-20)

| 기능 | 상태 | 구현 내용 |
|------|------|----------|
| Set Filter | ✅ 신규 구현 | `Filter.apply_set_filter/2`, `Grid.set_set_filter/3`, 컬럼 값 체크박스 드롭다운 |
| Multi Filter | ✅ 신규 구현 | `Filter.apply_multi_filter/3`, `Grid.set_multi_filter/3`, 한 컬럼 다중 AND 조건 |
| Filters Tool Panel | ✅ 신규 구현 | `Grid.toggle_filters_panel/1`, 사이드바 전체 필터 패널 |
| Group Cell Renderer | ✅ 신규 구현 | `group_cell_renderer: true` 옵션, 필드명+값+건수 enhanced 스타일 |
| Filter Demo Page | ✅ 신규 구현 | `/filter-demo` 라우트, 사이드바 "Filter Advanced (v1.2)" 메뉴 |

## ✅ v1.3 실시간 최소비용 갱신 + 1줄 차용 (2026-06-13)

| 기능 | 상태 | 구현 내용 |
|------|------|----------|
| View Cache | ✅ 신규 구현 | `grid.ex` fingerprint 기반 `view_cache` — `materialize/1`, `put_view_cache/2`, `invalidate_view_cache/1`. 뷰 영향 상태가 동일하면 파이프라인 재실행 생략 |
| Delta 적용 | ✅ 신규 구현 | `LiveViewGrid.Delta` — 변경 필드가 활성 정렬/필터/검색/그룹에 비관여 시 가시 행만 in-place 패치, 관여 시 캐시 무효화. `apply_to_rows/2` 부모 리스트 헬퍼 포함 |
| Realtime 1줄 차용 | ✅ 신규 구현 | `LiveViewGrid.Realtime.enable/3` — attach_hook 기반. PubSub 구독 + 원격 delta 수신(send_update) + 로컬 편집 자동 브로드캐스트(`broadcast_local` 옵션) |
| Component delta 경로 | ✅ 신규 구현 | `GridComponent.update(%{delta: event})` 분기 — `Grid.update_data` 전체 머지 없이 `Delta.apply_event`만 수행 |
| PubSub grid_id | ✅ 수정 | `PubSubBridge` 브로드캐스트 페이로드에 `grid_id` 포함 (수신 측 라우팅용) |
| Realtime Demo | ✅ 신규 구현 | `/realtime-demo` 라우트 + 사이드바 "Realtime (v1.3)" 메뉴. 브라우저 2개로 협업 편집 시연 |

설계 핵심: 캐시 무효화를 30여 개 상태 변경 함수에 심지 않고, **fingerprint(데이터+뷰 영향 상태) 비교**로
렌더 시점에 유효성을 판정 → stale 뷰가 구조적으로 불가능. 테스트: `test/liveview_grid/delta_test.exs`,
`test/liveview_grid_web/live/realtime_demo_live_test.exs` (21개).

## 📋 작업 문서 위치
- 현재 진행 중인 작업 계획: `.claude/tasks/current/`
- 완료된 작업 기록: `.claude/tasks/done/`
- 문서 템플릿: `.claude/templates/`
