# ReminderQueue

**iOS의 로컬 알림 64개 제한을 넘는 알림을 대기열로 관리하는 Swift 패키지입니다. 가장 빠른 알림만 시스템에 등록하고, 나머지는 앱이 `reconcile()`을 호출할 때 빈자리에 채웁니다. id 기준으로 중복을 막고, 핵심 로직은 Linux를 포함한 어디서나 단위 테스트할 수 있습니다.**

[English](README.md) · [한국어](README.ko.md)

## 해결하려는 문제

iOS는 앱 하나당 **대기 중인 로컬 알림을 최대 64개**까지만 보관합니다. 그 이상은 오류나 콜백 없이 조용히 버려집니다.
메모 타이머, 복약·학습 일정, 습관 앱처럼 사용자가 알림을 많이 만드는 앱은 결국 일부 알림을 잃게 됩니다.

흔한 우회 방법은 직접 짠 코드라서 테스트가 어렵습니다. `UNUserNotificationCenter`는 단위 테스트에서 생성할 수 없기 때문입니다.

## 주요 기능

| | |
|---|---|
| **64개를 넘는 대기열** | 가장 빨리 울릴 *N*개(기본 60개)만 시스템에 등록하고 나머지는 저장해 둡니다. `reconcile()`을 호출할 때마다 앞선 알림이 울린 자리를 뒤의 알림으로 채웁니다. |
| **중복 방지** | `id`가 중복 판단 기준입니다. 같은 id로 다시 예약하면 교체되고, 내용이 같으면 다시 등록하지 않습니다(내용 지문 비교). |
| **앱 종료·재실행 복구** | 전체 목록을 JSON으로 원자적으로 저장합니다. 앱이 강제 종료되거나 기기가 재부팅돼도 `reconcile()`이 불일치를 바로잡습니다. |
| **다른 알림은 건드리지 않음** | 식별자 접두어(`rq.`)가 붙은 알림만 관리합니다. |
| **테스트 가능** | 모든 로직은 `ReminderQueueCore`(Foundation만 사용, Linux에서도 빌드)에 있습니다. `ReminderQueueTesting`의 `FakeNotificationCenter`는 64개 제한을 그대로 재현하고 알림 도착·권한 거부·등록 실패를 시뮬레이션합니다. |
| **최신 API** | `async/await`, actor 격리, `Sendable` |

## 지원 환경

| | 최소 버전 |
|---|---|
| Swift | 5.9 이상 (CI: Linux에서 Swift 5.9 / 5.10 / 6.0, macOS에서 Xcode 16.4) |
| iOS / macOS / watchOS | 15 / 12 / 8 |
| Linux | `ReminderQueueCore`, `ReminderQueueTesting`만 |

## 설치 (Swift Package Manager)

Xcode에서 **File → Add Package Dependencies…**를 누르고 저장소 URL을 붙여넣습니다.

```swift
.package(url: "https://github.com/kook-2222/ReminderQueue.git", from: "1.0.0")
```

## 빠른 시작

```swift
import ReminderQueue

let scheduler = try ReminderScheduler.live()

try await scheduler.requestAuthorization()

// "120분 뒤에 알려줘"
try await scheduler.schedule(
    .after(120 * 60, id: "memo-42", title: "고객 전화", body: "갱신 건")
)

// 수정 = 같은 id로 다시 예약 (중복 생성 안 됨)
try await scheduler.cancel(id: "memo-42")
```

앱이 실행될 때와 활성화될 때마다 `reconcile()`을 호출하세요. 바뀐 것이 없으면 알림을 추가·삭제하지 않습니다(권한 상태와 대기 목록 조회는 합니다).

## 실제 사용 사례

- **메모·지연 알림 타이머**: "2시간 뒤 잠금화면에 이 메모 띄워줘"를 하루에도 여러 번
- **복약·학습·습관 일정**: 미리 만들어 두는 수십 개의 1회성 알림
- **행사 앱**: 여러 날에 걸친 세션별 알림
- 알림 예약 로직을 결정적으로 단위 테스트하고 싶은 모든 앱

## 알려진 제한사항

- **대기열 뒤쪽 알림은 앱이 실행돼야 등록됩니다.** iOS는 앱이 꺼져 있을 때 알림이 울려도 앱에 알려주지 않으므로, 빈자리 채우기는 `reconcile()` 시점에 일어납니다. 용량을 넘게 예약하고 앱을 전혀 열지 않으면 창 밖의 알림은 표시되지 않습니다. `BGAppRefreshTask`로 더 자주 호출할 수 있지만 실행 시점은 iOS가 결정합니다. 다음 `reconcile()` 전에 시각이 지나 버린 대기 알림은 표시되지 않고 버려지며, 전달된 알림과 같은 `ReconcileReport.expired`에 보고됩니다.
- 현재는 **1회성 알림만** 지원합니다(반복 알림은 로드맵 참고).
- 권한이 거부된 상태에서도 예약은 저장되며, 사용자가 알림을 켜면 표시됩니다. `ReconcileReport.authorizationStatus`로 확인하세요.
- `.timeSensitive`는 앱에 Time Sensitive Notifications capability가 있어야 합니다.
- iOS 26 AlarmKit 알람은 다루지 않습니다.

## 문서

[시작하기](Documentation/GettingStarted.md) · [API](Documentation/API.md) · [설계와 제한](Documentation/Design.md) · [로드맵](Documentation/Roadmap.md)

## 라이선스

MIT — [LICENSE](LICENSE) 참고. KOOK STUDIO가 관리합니다.
