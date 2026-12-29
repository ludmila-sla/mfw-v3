-module(mfw_auth).

-export([authorize/2, has_role/2, client_ip/1]).

-export_type([access/0, session/0]).

-type access() :: public | optional | session | active | {role, [binary()]}.
-type session() :: anonymous | #{token := binary(), user := map()}.

-spec authorize(access(), cowboy_req:req()) ->
    {ok, session()} | {error, unauthenticated | forbidden}.
authorize(public, _Request) ->
    {ok, anonymous};
authorize(optional, Request) ->
    case cowboy_req:header(<<"authorization">>, Request) of
        undefined -> {ok, anonymous};
        _ -> authorize(session, Request)
    end;
authorize(Access, Request) ->
    case mfw_session:from(Request) of
        {ok, Token, UserId} ->
            case mfw_users:get(UserId) of
                undefined -> {error, unauthenticated};
                #{<<"status">> := <<"deleted">>} -> {error, unauthenticated};
                User -> check(Access, #{token => Token, user => User})
            end;
        error ->
            {error, unauthenticated}
    end.

check(session, Session) ->
    {ok, Session};
check(Access, #{user := #{<<"suspendedAt">> := _}}) when Access =/= session ->
    {error, forbidden};
check(active, #{user := #{<<"status">> := <<"active">>}} = Session) ->
    {ok, Session};
check({role, Roles}, #{user := #{<<"status">> := <<"active">>} = User} = Session) ->
    case lists:any(fun(Role) -> has_role(User, Role) end, Roles) of
        true -> {ok, Session};
        false -> {error, forbidden}
    end;
check(_Access, _Session) ->
    {error, forbidden}.

-spec has_role(map(), binary()) -> boolean().
has_role(#{<<"roles">> := Roles}, Role) ->
    lists:member(Role, Roles).

-spec client_ip(cowboy_req:req()) -> binary().
client_ip(Request) ->
    #{trust_proxy := Trust} = persistent_term:get(mfw_config),
    {Peer, _Port} = cowboy_req:peer(Request),
    Forwarded = cowboy_req:header(<<"x-forwarded-for">>, Request, <<>>),
    case Trust andalso Forwarded =/= <<>> of
        true ->
            Last = lists:last(binary:split(Forwarded, <<",">>, [global])),
            binary:replace(Last, [<<" ">>, <<"\t">>], <<>>, [global]);
        false -> list_to_binary(inet:ntoa(Peer))
    end.
