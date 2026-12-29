-module(mfw_handler).

-behaviour(cowboy_handler).

-include_lib("kernel/include/logger.hrl").

-export([init/2]).

-export_type([result/0]).

-type result() ::
    {ok, map()}
    | {created, map()}
    | no_content
    | {error, mfw_error:code()}
    | {error, mfw_error:code(), cowboy:http_status()}
    | {denied, binary()}
    | {invalid, #{atom() | binary() => binary()}}.

-callback handle(Action :: atom(), cowboy_req:req(), mfw_auth:session()) -> result().

-type route() :: not_found | {module(), #{binary() => {atom(), mfw_auth:access()}}}.

-spec init(cowboy_req:req(), route()) -> {ok, cowboy_req:req(), route()}.
init(Request0, Route) ->
    Started = erlang:monotonic_time(microsecond),
    RequestId = mfw_request_id:from(Request0),
    ok = logger:update_process_metadata(#{request_id => RequestId}),
    Request1 = cowboy_req:set_resp_header(<<"x-request-id">>, RequestId, Request0),
    Method = cowboy_req:method(Request1),
    {Headers, Status, Body} = respond(Route, Method, Request1, RequestId),
    Request = cowboy_req:reply(
        Status,
        Headers#{<<"content-type">> => <<"application/json">>, <<"cache-control">> => <<"no-store">>},
        Body,
        Request1
    ),
    Elapsed = erlang:monotonic_time(microsecond) - Started,
    ok = mfw_metrics:count(<<"mfw_http_requests_total{class=\"", (integer_to_binary(Status div 100))/binary, "xx\"}">>),
    ok = mfw_metrics:count(<<"mfw_http_request_microseconds_total">>, Elapsed),
    ?LOG_INFO(#{
        event => request,
        method => Method,
        path => cowboy_req:path(Request),
        status => Status,
        duration_us => Elapsed
    }),
    {ok, Request, Route}.

respond(not_found, _Method, _Request, RequestId) ->
    encode(#{}, {error, not_found}, RequestId);
respond({Module, Methods}, Method, Request, RequestId) ->
    Effective =
        case Method of
            <<"HEAD">> -> <<"GET">>;
            _ -> Method
        end,
    case maps:find(Effective, Methods) of
        {ok, {Action, Access}} ->
            call(Module, Action, Access, Request, RequestId);
        error ->
            Listed = lists:sort(maps:keys(Methods) ++ [<<"HEAD">> || is_map_key(<<"GET">>, Methods)]),
            Allow = iolist_to_binary(lists:join(<<", ">>, Listed)),
            encode(#{<<"allow">> => Allow}, {error, validation_failed, 405}, RequestId)
    end.

call(Module, Action, Access, Request, RequestId) ->
    try
        Result =
            case mfw_auth:authorize(Access, Request) of
                {ok, Session} -> Module:handle(Action, Request, Session);
                {error, _} = Refused -> Refused
            end,
        encode(#{}, Result, RequestId)
    catch
        throw:unavailable ->
            encode(#{}, {error, internal, 503}, RequestId);
        throw:{reply, Reply} ->
            encode(#{}, Reply, RequestId);
        Class:Reason:Stacktrace ->
            logger:error(#{
                event => request_crashed,
                class => Class,
                reason => summary(Reason),
                stacktrace => [frame(Frame) || Frame <- Stacktrace]
            }),
            encode(#{}, {error, internal}, RequestId)
    end.

encode(Headers, Result, RequestId) ->
    case render(Result, RequestId) of
        {204, _} -> {Headers, 204, <<>>};
        {Status, Body} -> {Headers, Status, json:encode(Body)}
    end.

render({ok, Body}, _RequestId) ->
    {200, Body};
render({created, Body}, _RequestId) ->
    {201, Body};
render(no_content, _RequestId) ->
    {204, #{}};
render({invalid, Fields}, RequestId) ->
    {Status, Body} = mfw_error:response(validation_failed, RequestId),
    {Status, Body#{fields => Fields}};
render({denied, Message}, RequestId) ->
    {Status, Body} = mfw_error:response(forbidden, RequestId),
    {Status, Body#{message => Message}};
render({error, Code}, RequestId) ->
    mfw_error:response(Code, RequestId);
render({error, Code, Status}, RequestId) ->
    {_, Body} = mfw_error:response(Code, RequestId),
    {Status, Body}.

summary(Reason) when is_atom(Reason) ->
    Reason;
summary(Reason) when is_tuple(Reason), tuple_size(Reason) > 0, is_atom(element(1, Reason)) ->
    element(1, Reason);
summary(_Reason) ->
    redacted.

frame({Module, Function, Arguments, Location}) when is_list(Arguments) ->
    frame({Module, Function, length(Arguments), Location});
frame({Module, Function, Arity, Location}) ->
    {Module, Function, Arity, proplists:get_value(line, Location)}.
