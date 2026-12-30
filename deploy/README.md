# Deploy (1 VPS com nginx e systemd)

## Preparar (uma vez, como root)
- DNS de `SITE_HOST`, `API_HOST` e `MEDIA_HOST` apontando para a VPS; portas 80 e 443 abertas.
- Instalar: nginx, certbot (plugin nginx), Node 26 em `/usr/bin/node`, pnpm 12.31, Erlang/OTP 29, rebar3 3.28, MongoDB 9.0 (com `mongosh` e database tools), PostgreSQL 19, Redis 8, RabbitMQ 4 e o binário `weed` (SeaweedFS) em `/usr/local/bin`.
- Bancos, Redis e RabbitMQ devem escutar só em `127.0.0.1`.
- MongoDB: `replication.replSetName: rs0` em `/etc/mongod.conf`, reiniciar e `mongosh --eval 'rs.initiate()'`.
- PostgreSQL: `sudo -u postgres createdb mfw_financial` e definir a senha do usuário `postgres` (`\password postgres` no `psql`).
- RabbitMQ: `rabbitmqctl add_user mfw '<senha>'` e `rabbitmqctl set_permissions mfw '.*' '.*' '.*'`.
- Usuário e pastas:

      useradd --system --no-create-home mfw
      install -d -o mfw -g mfw /var/lib/mfw/s3
      install -d -m 755 /etc/mfw /opt/mfw/releases

- Ambiente: copiar `deploy/env/*.env.example` para `/etc/mfw/{web,core,financial}.env`, preencher e `chmod 600`. Segredos: `openssl rand -hex 24`.
- `/etc/mfw/s3.json` (dono `mfw`, `chmod 600`), com as mesmas chaves do `core.env`:

      {"identities": [{"name": "mfw", "credentials": [{"accessKey": "...", "secretKey": "..."}], "actions": ["Admin", "Read", "Write", "List"]}]}

- Serviços:

      cp deploy/systemd/*.service /etc/systemd/system/
      systemctl daemon-reload
      systemctl enable mfw-s3 mfw-core mfw-financial mfw-web
      systemctl start mfw-s3

- nginx e certificados:

      export SITE_HOST=... API_HOST=... MEDIA_HOST=...
      envsubst '$SITE_HOST $API_HOST $MEDIA_HOST' < deploy/nginx.conf > /etc/nginx/conf.d/mfw.conf
      nginx -t && systemctl reload nginx
      certbot --nginx -d "$SITE_HOST" -d "$API_HOST" -d "$MEDIA_HOST"

- `MFW_SUPPORT_EMAIL`: caixa que recebe recursos contra ban; precisa existir antes de publicar.
- `MFW_BAN_KEY` não pode mudar depois do primeiro uso. Guarde `/etc/mfw` fora da VPS: o backup não o inclui.

## Publicar e atualizar
Na raiz do repositório, com uma versão nova a cada publicação:

    sudo deploy/release.sh 0.1.0

Logs: `journalctl -u mfw-core` (idem `mfw-web`, `mfw-financial`, `mfw-s3`).

## Rollback
    sudo ln -sfn /opt/mfw/releases/<anterior> /opt/mfw/current
    sudo systemctl restart mfw-core mfw-financial mfw-web

Não desfaz mudança de dados; se houver, restaurar o backup.

## Backup e restauração
- `sudo deploy/backup.sh [destino]`: MongoDB, PostgreSQL e arquivos; o storage fica parado durante a cópia dos arquivos. Padrão: `deploy/backups/<data>`.
- `sudo deploy/restore.sh <diretório>`: recusa destino com dados em qualquer um dos três armazenamentos sem `MFW_RESTORE_OVERWRITE=yes`.
- Não entram: Redis (sessões; todos fazem login de novo), mensagens em trânsito no RabbitMQ e certificados.
- Agendar o backup (cron) e copiar para fora da VPS: não configurado.

## Depois de restaurar
O backup volta os dados no tempo, e os três armazenamentos são copiados em instantes diferentes. Comandos como root.

1. Antes de restaurar, se o banco atual ainda responder, guarde fora da VPS as exclusões de conta já pedidas ou feitas:

       mongosh --quiet mfw --eval 'JSON.stringify(db.users.find({$or:[{deleteAt:{$exists:true}},{status:"deleted"}]},{_id:1,deleteAt:1,status:1}).toArray())' > exclusoes.json

2. O `restore.sh` inicia os serviços ao terminar. Pare os serviços e descarte as filas, que se referem aos bancos anteriores:

       systemctl stop mfw-web mfw-core mfw-financial
       rabbitmqctl purge_queue mfw.core
       rabbitmqctl purge_queue mfw.financial

3. Marque para reenvio os eventos desde um dia antes do backup (os consumidores ignoram repetidos), trocando a data:

       mongosh --quiet mfw --eval 'db.outbox.updateMany({occurredAt:{$gte:Date.parse("2026-01-01T00:00:00Z")}},{$set:{sent:false}})'
       PGPASSWORD=... psql -h 127.0.0.1 -U postgres -d mfw_financial -c "UPDATE outbox SET sent_at = NULL WHERE created_at >= '2026-01-01T00:00:00Z'"

4. Reaplique cada exclusão de `exclusoes.json` que não existe no banco restaurado: grave o `deleteAt` (conta já excluída: use `0`) e o job de expurgo conclui. O cancelamento da assinatura dessas contas deve ser conferido no provedor de pagamento:

       mongosh --quiet mfw --eval 'db.users.updateOne({_id:"ID"},{$set:{deleteAt:0}})'

5. Suba com `systemctl start mfw-core mfw-financial mfw-web`.

Se o banco atual estiver perdido, exclusões pedidas depois do backup só podem ser recuperadas pelos pedidos dos próprios titulares.

## Recurso contra ban
A pessoa escreve para `MFW_SUPPORT_EMAIL`.

- Conta suspensa e não excluída: reative pela administração.
- Conta encerrada (banida) e não excluída: a administração não reativa (409). Aceite o recurso do processo, se houver um aberto no app; senão, reabra por comando, que não fica na auditoria (`ID` é o id do usuário):

        export ID="..."
        mongosh --quiet mfw --eval 'db.users.updateOne({_id: process.env.ID}, {$unset: {closedAt: "", suspendedAt: ""}}); printjson(db.bans.deleteMany({userId: process.env.ID}))'

- Conta já excluída: peça o celular que ela usava e apague o ban, que libera o celular e o login Google:

        export KEY="$(grep '^MFW_BAN_KEY=' /etc/mfw/core.env | cut -d= -f2-)"
        export PHONE="+5511999999999"
        mongosh --quiet mfw --eval 'const id = require("crypto").createHmac("sha256", process.env.KEY).update("phone:" + process.env.PHONE).digest("hex").toUpperCase(); const ban = db.bans.findOne({_id: id}); if (ban) printjson(db.bans.deleteMany({userId: ban.userId})); else print("sem ban")'

A conta excluída não volta; a pessoa faz um cadastro novo.

## Indisponível em produção
- SMS: sem provedor real, o cadastro por telefone não conclui.
- Pagamento e PIX: sem provedor real, não há assinatura.
- Alertas (`alerts.yml`): sem Prometheus nem envio configurados.
