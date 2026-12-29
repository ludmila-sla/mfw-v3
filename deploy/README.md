# Deploy (1 VPS com Docker Compose)

## Preparar
- DNS de `SITE_HOST`, `API_HOST` e `MEDIA_HOST` apontando para a VPS; portas 80 e 443 abertas. O Caddy emite os certificados.
- `cp deploy/env.example deploy/production.env`, preencher e `chmod 600`. Segredos: `openssl rand -hex 24`.
- `MFW_SUPPORT_EMAIL`: caixa que recebe recursos contra ban; precisa existir antes de publicar.
- `MFW_BAN_KEY` não pode mudar depois do primeiro uso. Guarde o `production.env` fora da VPS: o backup não o inclui.

## Publicar e atualizar
Na raiz do repositório, com `MFW_VERSION` novo a cada versão:

    docker compose --env-file deploy/production.env -f deploy/compose.yaml build
    docker compose --env-file deploy/production.env -f deploy/compose.yaml up -d --wait

## Rollback
Voltar `MFW_VERSION` para a versão anterior (imagem ainda presente na VPS) e repetir o `up -d --wait`. Não desfaz mudança de dados; se houver, restaurar o backup.

## Backup e restauração
- `deploy/backup.sh [destino]`: MongoDB, PostgreSQL e arquivos; o storage fica parado durante a cópia dos arquivos. Padrão: `deploy/backups/<data>`.
- `deploy/restore.sh <diretório>`: recusa destino com dados em qualquer um dos três armazenamentos sem `MFW_RESTORE_OVERWRITE=yes`.
- Não entram: Redis (sessões; todos fazem login de novo), mensagens em trânsito no RabbitMQ e certificados.
- Agendar o backup (cron) e copiar para fora da VPS: não configurado.

## Depois de restaurar
O backup volta os dados no tempo, e os três armazenamentos são copiados em instantes diferentes. `dc` abaixo é o `docker compose` com `--env-file` e `-f` de produção.

1. Antes de restaurar, se o banco atual ainda responder, guarde fora da VPS as exclusões de conta já pedidas ou feitas:

       dc exec -T mongo mongosh --quiet mfw --eval 'JSON.stringify(db.users.find({$or:[{deleteAt:{$exists:true}},{status:"deleted"}]},{_id:1,deleteAt:1,status:1}).toArray())' > exclusoes.json

2. O `restore.sh` sobe tudo ao terminar. Pare os serviços e descarte as filas, que se referem aos bancos anteriores:

       dc stop proxy web core financial
       dc exec -T rabbitmq rabbitmqctl purge_queue mfw.core
       dc exec -T rabbitmq rabbitmqctl purge_queue mfw.financial

3. Marque para reenvio os eventos desde um dia antes do backup (os consumidores ignoram repetidos), trocando a data:

       dc exec -T mongo mongosh --quiet mfw --eval 'db.outbox.updateMany({occurredAt:{$gte:Date.parse("2026-01-01T00:00:00Z")}},{$set:{sent:false}})'
       dc exec -T postgres psql -U postgres -d mfw_financial -c "UPDATE outbox SET sent_at = NULL WHERE created_at >= '2026-01-01T00:00:00Z'"

4. Reaplique cada exclusão de `exclusoes.json` que não existe no banco restaurado: grave o `deleteAt` (conta já excluída: use `0`) e o job de expurgo conclui. O cancelamento da assinatura dessas contas deve ser conferido no provedor de pagamento:

       dc exec -T mongo mongosh --quiet mfw --eval 'db.users.updateOne({_id:"ID"},{$set:{deleteAt:0}})'

5. Suba com `dc up -d --wait`.

Se o banco atual estiver perdido, exclusões pedidas depois do backup só podem ser recuperadas pelos pedidos dos próprios titulares.

## Recurso contra ban
A pessoa escreve para `MFW_SUPPORT_EMAIL`.

- Conta suspensa e não excluída: reative pela administração.
- Conta encerrada (banida) e não excluída: a administração não reativa (409). Aceite o recurso do processo, se houver um aberto no app; senão, reabra por comando, que não fica na auditoria (`ID` é o id do usuário):

        export ID="..."
        dc exec -T -e ID mongo mongosh --quiet mfw --eval 'db.users.updateOne({_id: process.env.ID}, {$unset: {closedAt: "", suspendedAt: ""}}); printjson(db.bans.deleteMany({userId: process.env.ID}))'

- Conta já excluída: peça o celular que ela usava e apague o ban, que libera o celular e o login Google:

        export KEY="$(grep '^MFW_BAN_KEY=' deploy/production.env | cut -d= -f2-)"
        export PHONE="+5511999999999"
        dc exec -T -e KEY -e PHONE mongo mongosh --quiet mfw --eval 'const id = require("crypto").createHmac("sha256", process.env.KEY).update("phone:" + process.env.PHONE).digest("hex").toUpperCase(); const ban = db.bans.findOne({_id: id}); if (ban) printjson(db.bans.deleteMany({userId: ban.userId})); else print("sem ban")'

A conta excluída não volta; a pessoa faz um cadastro novo.

## Indisponível em produção
- SMS: sem provedor real, o cadastro por telefone não conclui.
- Pagamento e PIX: sem provedor real, não há assinatura.
- Alertas (`alerts.yml`): sem Prometheus nem envio configurados.
