# Kikio — O futebol em todos os detalhes.

App de futebol em Flutter (preto e roxo). Projeto de fãs, sem fins lucrativos.

## Estado real
- Pronto no código: abas Início, Jogos, Tabelas (classificação) e Favoritos (salvos no aparelho).
- Notícias: ainda não desenvolvida.
- Dados reais: SÓ funcionam depois dos passos abaixo. O código ainda NÃO foi compilado nem testado.

## Dados (gratuito): football-data.org
Cobre 12 competições (Brasileirão Série A, Premier League, La Liga, Serie A, Bundesliga, Ligue 1, Champions, Primeira Liga, Eredivisie, Championship, Eurocopa, Copa do Mundo), limite de 10 requisições por minuto. Confira os termos no site deles.

## Passo a passo pelo celular
1. Crie conta grátis em football-data.org e copie seu token.
2. Em dash.cloudflare.com: Workers & Pages > Create > Worker. Cole o conteúdo de `cloudflare-worker.js`, publique.
3. No Worker: Settings > Variables and Secrets > adicione o SEGREDO `FOOTBALL_DATA_KEY` com seu token.
4. Copie a URL do Worker (termina em workers.dev).
5. No GitHub, repositório `kikio`: envie estes arquivos (nunca o token).
6. No repositório: Settings > Secrets and variables > Actions > aba Variables > New variable: nome `KIKIO_API_BASE_URL`, valor = URL do Worker (sem barra no final).
7. Aba Actions > Build APK > Run workflow. Ao terminar, baixe o APK em "Artifacts" e instale no Android.

iPhone: fica para depois (exige Mac e conta Apple de desenvolvedor).
