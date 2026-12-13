# 外部基準の使い方

守る結果から脅威と防御を導いた後に、対象に合う基準で見落としを確かめる。基準は新たに確認すべき問いを導く根拠として使う。準拠を求められた場合は、対象版、適用条件、要求番号、対応する設計と証拠、例外と決定者を要求ごとに記録する。

| 基準 | 使う場面と問い |
|---|---|
| [OWASP ASVS](https://owasp.org/www-project-application-security-verification-standard/) | アプリケーション防御の設計で、確認可能な要件と証拠が揃うかを確かめる。 |
| [OWASP Top 10:2025](https://owasp.org/Top10/2025/) | Web アプリケーションの認可、設定、供給経路、例外処理などを見直す。 |
| [OWASP API Security Top 10:2023](https://owasp.org/API-Security/editions/2023/en/0x11-t10/) | API で、対象・項目・機能の認可、資源消費、業務機能の悪用を照合する。 |
| [OWASP LLM Top 10:2025](https://genai.owasp.org/llm-top-10/) | LLM が関わる情報や操作で、プロンプト注入、出力、委任、情報開示、資源消費を見直す。 |
| [CWE Top 25](https://cwe.mitre.org/top25/) | 発生した実装上の問題を原因となる弱点に対応させ、同じ原因がほかにないか調べる。 |
| [MITRE ATT&CK](https://attack.mitre.org/tactics/enterprise/) | 侵害後の権限拡大、横展開、持ち出し、証跡の喪失、業務への影響を照合する。 |
| [STRIDE](https://learn.microsoft.com/en-us/azure/security/develop/threat-modeling-tool-threats) | 信頼境界で、なりすまし、改ざん、否認、漏えい、妨害、権限昇格が成立する条件を見直す。 |
| [攻撃木](https://cheatsheetseries.owasp.org/cheatsheets/Threat_Modeling_Cheat_Sheet.html) | 複数の成立条件や代替経路があるときに、その論理関係を明示する。 |
| [SLSA](https://slsa.dev/spec/v1.2/verifying-artifacts) | ビルド・配布で、成果物の出所と、その証明を信頼できる根拠を確かめる。 |
| [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | 対象製品と版に適用できる設定を選び、実効設定との差を確かめる。 |
