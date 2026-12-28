-module(mfw_bans).

-export([add/1, remove/1, banned/2, purge/0]).

-define(COLLECTION, <<"bans">>).

-spec add(map()) -> ok.
add(#{<<"_id">> := UserId} = User) ->
    #{ban_retention_days := Days} = persistent_term:get(mfw_config),
    Now = mfw_clock:now(),
    lists:foreach(fun(Id) ->
        _ = mfw_db:insert(?COLLECTION, #{<<"_id">> => Id, <<"userId">> => UserId,
            <<"createdAt">> => Now, <<"expiresAt">> => Now + Days * 86400})
    end, identifiers(User)).

-spec remove(map()) -> ok.
remove(#{<<"_id">> := UserId}) ->
    _ = mfw_db:delete(?COLLECTION, #{<<"userId">> => UserId}),
    ok.

-spec banned(phone | google, binary()) -> boolean().
banned(Kind, Value) ->
    mfw_db:count(?COLLECTION, #{<<"_id">> => digest(Kind, Value),
        <<"expiresAt">> => #{<<"$gt">> => mfw_clock:now()}}) > 0.

-spec purge() -> ok.
purge() ->
    _ = mfw_db:delete(?COLLECTION, #{<<"expiresAt">> => #{<<"$lte">> => mfw_clock:now()}}),
    ok.

identifiers(User) ->
    [digest(Kind, maps:get(Field, User))
        || {Kind, Field} <- [{phone, <<"phone">>}, {google, <<"googleSub">>}],
            is_map_key(Field, User)].

digest(Kind, Value) ->
    #{ban_key := Key} = persistent_term:get(mfw_config),
    binary:encode_hex(crypto:mac(hmac, sha256, Key, [atom_to_binary(Kind), $:, Value])).
