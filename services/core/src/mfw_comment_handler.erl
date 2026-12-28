-module(mfw_comment_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(comments, Request, Session) ->
    {ok, mfw_comments:page(Session, binding(slug, Request), binding(chapter, Request), Request)};
handle(comment, Request, Session) ->
    Input = mfw_input:body(Request, #{<<"text">> => {text, 1, 2000}, <<"spoiler">> => boolean,
        <<"blockId">> => {optional, {string, 64}}, <<"parentId">> => {optional, {string, 64}}}),
    {created, mfw_comments:create(Session, binding(slug, Request), binding(chapter, Request),
        Input)};
handle(delete_comment, Request, Session) ->
    done(mfw_comments:delete(Session, binding(comment, Request)));
handle(like, Request, Session) ->
    done(mfw_comments:like(Session, binding(comment, Request)));
handle(unlike, Request, Session) ->
    done(mfw_comments:unlike(Session, binding(comment, Request))).

binding(Name, Request) ->
    cowboy_req:binding(Name, Request).

done(ok) ->
    no_content.
