-module(fin_api_handler).

-include_lib("kernel/include/logger.hrl").

-export([init/2]).

-define(MAX_BODY, 16384).

-spec init(cowboy_req:req(), atom()) -> {ok, cowboy_req:req(), atom()}.
init(Request0, Route) ->
    RequestId = request_id(cowboy_req:header(<<"x-request-id">>, Request0, <<>>)),
    ok = logger:update_process_metadata(#{request_id => RequestId}),
    Request = cowboy_req:set_resp_header(<<"x-request-id">>, RequestId, Request0),
    Result =
        try
            route(Route, cowboy_req:method(Request), Request)
        catch
            throw:unavailable -> {error, unavailable};
            Class:Reason:Stack ->
                ?LOG_ERROR(#{event => request_failed, class => Class, reason => Reason,
                    stack => [{M, F} || {M, F, _, _} <- Stack]}),
                {error, internal}
        end,
    Replied = reply(Result, Request),
    ok = fin_metrics:count(<<"mfw_financial_http_requests_total">>),
    ?LOG_INFO(#{event => request, method => cowboy_req:method(Request),
        path => cowboy_req:path(Request), outcome => outcome(Result)}),
    {ok, Replied, Route}.

outcome({ok, Status, _}) -> Status;
outcome({error, Code}) -> Code;
outcome(no_content) -> 204.

request_id(Received) ->
    case re:run(Received, <<"\\A[A-Za-z0-9_-]{8,64}\\z">>, [{capture, none}]) of
        match -> Received;
        nomatch -> binary:encode_hex(crypto:strong_rand_bytes(16), lowercase)
    end.

route(webhook, <<"POST">>, Request) ->
    case cowboy_req:read_body(Request, #{length => ?MAX_BODY}) of
        {ok, Body, _} -> webhook(Body, cowboy_req:header(<<"x-signature">>, Request));
        {more, _, _} -> {error, validation_failed}
    end;
route(subscription, Method, Request) ->
    case fin_auth:account(cowboy_req:header(<<"authorization">>, Request)) of
        {ok, #{<<"id">> := UserId} = Account} -> subscription(Method, UserId, Account);
        Refused -> Refused
    end;
route(Route, Method, Request) ->
    case fin_auth:account(cowboy_req:header(<<"authorization">>, Request)) of
        {ok, Account} -> account(Route, Method, Account, Request);
        Refused -> Refused
    end.

account(data_export, <<"GET">>, #{<<"id">> := UserId}, _) ->
    {ok, 200, fin_export:of_user(UserId)};
account(data_export, _, _, _) ->
    {error, not_found};
account(earnings, <<"GET">>, #{<<"id">> := UserId}, _) ->
    {ok, 200, fin_fund:earnings(UserId)};
account(withdrawals, <<"GET">>, #{<<"id">> := UserId}, _) ->
    {ok, 200, #{items => fin_withdrawals:list(UserId)}};
account(withdrawals, <<"POST">>, #{<<"id">> := UserId, <<"status">> := <<"active">>,
        <<"adultEligible">> := true, <<"suspended">> := false}, Request) ->
    case body(Request) of
        {ok, #{<<"requestId">> := Id, <<"amountCents">> := Amount, <<"pixKey">> := Key}} ->
            case fin_withdrawals:request(UserId, Id, Amount, Key) of
                {ok, Withdrawal} -> {ok, 201, Withdrawal};
                Refused -> Refused
            end;
        _ ->
            {error, validation_failed}
    end;
account(withdrawals, <<"POST">>, _, _) ->
    {error, forbidden};
account(Route, Method, #{<<"roles">> := Roles}, Request) ->
    case lists:member(<<"admin">>, Roles) of
        true -> admin(Route, Method, Request);
        false -> {error, forbidden}
    end.

admin(periods, <<"GET">>, _) ->
    {ok, 200, #{items => fin_fund:periods()}};
admin(close, <<"POST">>, Request) ->
    case body(Request) of
        {ok, #{<<"adRevenueCents">> := Ad}} ->
            case fin_fund:close(cowboy_req:binding(month, Request), Ad) of
                {ok, Period} -> {ok, 200, Period};
                Refused -> Refused
            end;
        _ ->
            {error, validation_failed}
    end;
admin(release, <<"POST">>, Request) ->
    case fin_fund:release(cowboy_req:binding(month, Request)) of
        ok -> no_content;
        Refused -> Refused
    end;
admin(_, _, _) ->
    {error, not_found}.

body(Request) ->
    case cowboy_req:read_body(Request, #{length => ?MAX_BODY}) of
        {ok, Body, _} -> decode(Body);
        {more, _, _} -> error
    end.

subscription(<<"GET">>, UserId, _) ->
    {ok, 200, fin_subscriptions:status(UserId)};
subscription(<<"POST">>, _, #{<<"deleteAt">> := DeleteAt}) when DeleteAt =/= null ->
    {error, conflict};
subscription(<<"POST">>, UserId, #{<<"status">> := <<"active">>}) ->
    case fin_subscriptions:start(UserId) of
        {ok, Checkout} -> {ok, 201, Checkout};
        Refused -> Refused
    end;
subscription(<<"POST">>, _, _) ->
    {error, forbidden};
subscription(<<"DELETE">>, UserId, _) ->
    case fin_subscriptions:cancel(UserId) of
        ok -> no_content;
        Refused -> Refused
    end;
subscription(_, _, _) ->
    {error, not_found}.

webhook(Body, Signature) ->
    #{webhook_secret := Secret} = persistent_term:get(fin_config),
    case fin_signature:verify(Secret, Signature, Body, erlang:system_time(second)) of
        true ->
            case decode(Body) of
                {ok, Event} ->
                    case fin_subscriptions:apply_event(Event) of
                        {error, invalid} -> {error, validation_failed};
                        {error, not_found} -> {error, not_found};
                        {error, unavailable} -> {error, unavailable};
                        _ -> no_content
                    end;
                error ->
                    {error, validation_failed}
            end;
        false ->
            {error, unauthenticated}
    end.

decode(Body) ->
    try
        {ok, json:decode(Body)}
    catch
        error:_ -> error
    end.

reply(no_content, Request) ->
    cowboy_req:reply(204, Request);
reply({ok, Status, Body}, Request) ->
    send(Status, Body, Request);
reply({error, Code}, Request) ->
    #{request_id := Id} = logger:get_process_metadata(),
    {Status, Message} = error_info(Code),
    send(Status, #{code => Code, message => Message, requestId => Id}, Request).

send(Status, Body, Request) ->
    cowboy_req:reply(Status, #{<<"content-type">> => <<"application/json">>,
        <<"cache-control">> => <<"no-store">>}, json:encode(Body), Request).

error_info(validation_failed) -> {400, <<"Requisição inválida"/utf8>>};
error_info(unauthenticated) -> {401, <<"Não autenticado"/utf8>>};
error_info(forbidden) -> {403, <<"Acesso negado">>};
error_info(not_found) -> {404, <<"Não encontrado"/utf8>>};
error_info(conflict) -> {409, <<"Conflito">>};
error_info(unavailable) -> {503, <<"Serviço indisponível"/utf8>>};
error_info(internal) -> {500, <<"Erro interno">>}.
