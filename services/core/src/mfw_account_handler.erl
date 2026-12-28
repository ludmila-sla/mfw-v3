-module(mfw_account_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(login, Request, anonymous) ->
    #{<<"idToken">> := IdToken} = mfw_input:body(Request, #{<<"idToken">> => {string, 8192}}),
    login(mfw_account:login(IdToken), Request);
handle(logout, _Request, #{token := Token}) ->
    ok = mfw_session:delete(Token),
    no_content;
handle(me, _Request, #{user := User}) ->
    {ok, mfw_account:view(User)};
handle(adult_content, Request, #{user := #{<<"_id">> := Id} = User}) ->
    #{<<"enabled">> := Enabled} = mfw_input:body(Request, #{<<"enabled">> => boolean}),
    case Enabled andalso not mfw_age:adult(User) of
        true ->
            {error, forbidden};
        false ->
            {ok, _} = mfw_users:set(Id, #{<<"adultOptIn">> => Enabled}),
            no_content
    end;
handle(phone, Request, #{user := User}) ->
    #{<<"phone">> := Phone} = mfw_input:body(Request, #{<<"phone">> => {string, 32}}),
    mfw_account:request_code(User, Phone, mfw_auth:client_ip(Request));
handle(verify, Request, #{user := #{<<"_id">> := Id}}) ->
    #{<<"code">> := Code} = mfw_input:body(Request, #{<<"code">> => {string, 16}}),
    mfw_account:verify_phone(Id, Code);
handle(registration, Request, #{user := #{<<"_id">> := Id}}) ->
    Spec = #{<<"username">> => {string, 100}, <<"name">> => {string, 800},
        <<"birthDate">> => {string, 32}},
    #{<<"username">> := Username, <<"name">> := Name, <<"birthDate">> := Birth} =
        mfw_input:body(Request, Spec),
    mfw_account:register(Id, Username, Name, Birth).

login({error, unauthenticated} = Refused, Request) ->
    case mfw_rate:allow([{[<<"login:">>, mfw_auth:client_ip(Request)], 20, 60}]) of
        true -> Refused;
        false -> {error, rate_limited}
    end;
login(Result, _Request) ->
    Result.
