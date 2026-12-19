# PocketRisu 커스텀 빌드

[빌드 실행 및 다운로드](https://github.com/plasticimg/PocketRisu/actions/workflows/custom.yml)

매일 한국 시간 오전 11시 21분에 공식 최신 릴리스를 확인합니다. 실행은 지연될 수 있습니다. 새 버전의 소스에 features.patch를 적용하고 테스트가 통과하면 dist를 빌드합니다. 충돌하면 빌드를 중단합니다.

1. 성공한 실행의 Artifacts에서 사용 중인 공식 포터블과 버전이 같은 ZIP을 받습니다.
2. 서버를 종료하고 포터블 폴더를 백업합니다.
3. 기존 dist를 다른 위치로 옮기고 압축 안의 dist를 넣습니다. 다시 실행하고 Ctrl+F5로 새로 고칩니다.

공식 업데이트 후 같은 버전의 수정판을 다시 적용하세요. 이 작업은 PC에 자동 설치되지 않습니다.

## 포함 기능
- 프롬프트 템플릿의 Lorebook 블록 역할 선택
- 새 답변만 자동 번역하며 기존 캐시 표시와 함께 사용 가능
- 메인 답변 생성 중 이전 메시지의 LLM 번역 허용

## Oracle Linux 자동 적용

일반 사용자로 install.sh를 실행하면 pocketrisu.service의 설치 폴더를 확인하고 별도의 pocketrisu-screen.timer를 등록합니다. 공식 업데이트 버튼을 그대로 사용하세요. 같은 버전의 공개 빌드가 있으면 10분 이내 또는 다음 점검 때 화면을 교체합니다. 브라우저를 새로 고치세요. 설치 전 포크의 배포 파일을 신뢰할 수 있는지 확인하세요. 각 버전의 원본 화면은 ~/.pocketrisu-screen/original-버전 에 보관하므로 디스크 사용량이 늘어납니다.

자동 적용 중지 및 현재 버전 원본 복구

```bash
sudo systemctl disable --now pocketrisu-screen.timer && sudo systemctl stop pocketrisu-screen.service && /usr/bin/python3 -I ~/.pocketrisu-screen/screen.py --restore
```
