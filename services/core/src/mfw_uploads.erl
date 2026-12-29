-module(mfw_uploads).

-export([start/4, claim/3, forget_user/1, purge/0]).

-define(COLLECTION, <<"uploads">>).
-define(MAX_BYTES, 5242880).
-define(VALID_SECONDS, 3600).

-spec start(binary(), binary(), binary(), integer()) -> mfw_handler:result().
start(UserId, Kind, ContentType, Size) ->
    Errors = maps:from_list(
        [{contentType, <<"Use JPEG, PNG ou WebP">>} || extension(ContentType) =:= error] ++
        [{size, <<"A imagem pode ter até 5 MB"/utf8>>} || Size < 1 orelse Size > ?MAX_BYTES]),
    case map_size(Errors) of
        0 ->
            case mfw_rate:allow([{[<<"upload:">>, UserId], 30, 3600}]) of
                true -> create(UserId, Kind, ContentType, Size);
                false -> {error, rate_limited}
            end;
        _ ->
            {invalid, Errors}
    end.

create(UserId, Kind, ContentType, Size) ->
    Id = mfw_session:random_id(),
    ok = mfw_s3:ensure_bucket(),
    ok = mfw_db:insert(?COLLECTION, #{
        <<"_id">> => Id,
        <<"owner">> => UserId,
        <<"kind">> => Kind,
        <<"contentType">> => ContentType,
        <<"size">> => Size,
        <<"createdAt">> => erlang:system_time(second)
    }),
    {created, (mfw_s3:upload_url(staging(Id), ContentType, Size))#{uploadId => Id}}.

-spec claim(binary(), binary(), binary()) -> binary().
claim(UserId, Kind, Id) ->
    Since = erlang:system_time(second) - ?VALID_SECONDS,
    Filter = #{<<"_id">> => Id, <<"owner">> => UserId, <<"kind">> => Kind,
        <<"createdAt">> => #{<<"$gt">> => Since}},
    case mfw_db:find_one(?COLLECTION, Filter) of
        undefined -> refuse(<<"Envio não encontrado ou expirado"/utf8>>);
        Upload -> store(Kind, Upload)
    end.

-spec forget_user(binary()) -> ok.
forget_user(UserId) ->
    Pending = mfw_db:find(?COLLECTION, #{<<"owner">> => UserId}, #{}),
    lists:foreach(fun(#{<<"_id">> := Id}) -> ok = remove(Id) end, Pending).

-spec purge() -> ok.
purge() ->
    Before = erlang:system_time(second) - ?VALID_SECONDS,
    Expired = mfw_db:find(?COLLECTION, #{<<"createdAt">> => #{<<"$lte">> => Before}}, #{limit => 500}),
    mfw_jobs:each(fun(#{<<"_id">> := Id}) -> ok = remove(Id) end, Expired).

store(Kind, #{<<"_id">> := Id, <<"contentType">> := ContentType, <<"size">> := Size}) ->
    case mfw_s3:get(staging(Id)) of
        {ok, Body} when byte_size(Body) =:= Size ->
            case sniff(Body) =:= ContentType of
                true -> publish(Kind, Id, ContentType, Body);
                false -> discard(Id)
            end;
        {ok, _} ->
            discard(Id);
        not_found ->
            refuse(<<"Arquivo ainda não enviado"/utf8>>)
    end.

publish(Kind, Id, ContentType, Body) ->
    Key = <<(folder(Kind))/binary, (mfw_session:random_id())/binary, ".", (extension(ContentType))/binary>>,
    ok = mfw_s3:put(Key, ContentType, Body),
    ok = remove(Id),
    Key.

folder(<<"evidence">>) -> <<"evidence/">>;
folder(_) -> <<"images/">>.

-spec discard(binary()) -> no_return().
discard(Id) ->
    ok = remove(Id),
    refuse(<<"O conteúdo não é uma imagem do tipo informado"/utf8>>).

remove(Id) ->
    ok = mfw_s3:delete(staging(Id)),
    _ = mfw_db:delete(?COLLECTION, #{<<"_id">> => Id}),
    ok.

-spec refuse(binary()) -> no_return().
refuse(Message) ->
    throw({reply, {invalid, #{uploadId => Message}}}).

staging(Id) ->
    <<"staging/", Id/binary>>.

sniff(<<16#FF, 16#D8, 16#FF, _/binary>>) -> <<"image/jpeg">>;
sniff(<<16#89, "PNG\r\n", 16#1A, "\n", _/binary>>) -> <<"image/png">>;
sniff(<<"RIFF", _:4/binary, "WEBP", _/binary>>) -> <<"image/webp">>;
sniff(_) -> unknown.

extension(<<"image/jpeg">>) -> <<"jpg">>;
extension(<<"image/png">>) -> <<"png">>;
extension(<<"image/webp">>) -> <<"webp">>;
extension(_) -> error.
