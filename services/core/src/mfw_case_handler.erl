-module(mfw_case_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(Action, Request, #{user := #{<<"status">> := <<"active">>} = User}) ->
    act(Action, Request, User);
handle(_Action, _Request, _Session) ->
    {error, forbidden}.

act(cases, _Request, User) ->
    {ok, mfw_cases:mine(User)};
act(respond, Request, User) ->
    ok = mfw_cases:respond(User, cowboy_req:binding('case', Request), statement(Request)),
    no_content;
act(appeal, Request, User) ->
    ok = mfw_cases:appeal(User, cowboy_req:binding('case', Request), statement(Request)),
    no_content.

statement(Request) ->
    #{<<"text">> := Text} = mfw_input:body(Request, #{<<"text">> => {text, 1, 4000}}),
    Text.
