# PocketRisu 커스텀 빌드

[빌드 실행 및 다운로드](https://github.com/plasticimg/PocketRisu/actions/workflows/custom.yml)

매일 한국 시간 오전 11시 21분에 공식 최신 릴리스를 확인합니다. 실행은 지연될 수 있습니다. 새 버전의 소스에 features.patch를 적용하고 테스트가 통과하면 dist를 빌드합니다. 충돌하면 빌드를 중단합니다.

## 사용량 통계 백업

설정 → 시스템 → 사용량에서 **전체 통계 내보내기**를 누르면 기간이나 필터와 관계없이 모든 사용량 기록이 JSON 파일로 저장됩니다. 모델, 제공자, 시각, 토큰 수 등은 포함되며 대화 내용, 요청·응답 본문, 인증 헤더는 제외됩니다. 일반 .bin 백업과 별도로 보관하세요. 파일 크기 한도는 100MB입니다.

**통계 불러오기**에서 JSON 파일을 선택하고 건수를 확인하면 기존 통계에 병합됩니다. 모든 통계 열이 같은 행은 양쪽에서 더 많은 쪽의 건수를 유지합니다. 예를 들어 동일한 행이 기존 2건, 백업 3건이면 1건을 추가합니다. 삽입 중 오류가 발생하면 해당 파일의 변경을 전부 취소합니다.

## 기존 수정 기능

- 프롬프트 템플릿의 Lorebook 역할 선택
- 새 답변만 자동 번역하며 기존 캐시 표시와 함께 사용 가능
- 메인 답변 생성 중 이전 메시지의 LLM 번역 허용

## Oracle Linux 포터블 설치

기존 화면 전용 타이머 사용자는 아래 설치를 한 번 다시 실행하세요. 개인 포크를 신뢰하는 경우에만 사용하세요. 진행 중인 생성과 저장이 끝난 후 포터블 소유자 계정으로 실행합니다. 마지막 명령은 서비스를 잠시 재시작합니다.

```bash
curl -fsSL https://raw.githubusercontent.com/plasticimg/PocketRisu/main/custom/install.sh -o ~/pocketrisu-usage-install.sh &&
bash ~/pocketrisu-usage-install.sh &&
sudo systemctl restart pocketrisu.service &&
systemctl is-active pocketrisu.service
```

마지막에 active가 나오면 브라우저에서 강력 새로고침을 하세요. 설치기는 서비스 작업 폴더와 버전을 확인하고 custom-v버전-usage2 릴리스의 screen.zip 체크섬 및 원본 서버 모듈 해시를 검증합니다. dist와 server/node/request-logs.cjs를 교체하고 원본을 ~/.pocketrisu-screen에 보관합니다. 설치 과정에서는 DB를 변경하지 않습니다.

공식 업데이트 버튼을 계속 사용할 수 있습니다. 공식 업데이트 후 타이머가 약 10분마다 같은 버전의 수정판을 찾아 적용합니다. 자동으로 실행 중인 채팅을 끊지 않도록 타이머는 서비스를 재시작하지 않습니다. 새 수정판이 설치되면 한 번 sudo systemctl restart pocketrisu.service를 실행하고 새로고침하세요. Waiting for matching usage build가 나오면 해당 버전의 배포가 끝난 뒤 설치 명령을 다시 실행하세요.

## 자동 적용 중지 및 현재 버전 원본 복구

```bash
sudo systemctl disable --now pocketrisu-screen.timer &&
sudo systemctl stop pocketrisu-screen.service &&
/usr/bin/python3 -I ~/.pocketrisu-screen/screen.py --restore &&
sudo systemctl restart pocketrisu.service
```

원본 복구 후에도 가져온 사용량 기록은 남습니다.
