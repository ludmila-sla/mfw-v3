-module(mfw_social_handler).

-behaviour(mfw_handler).

-export([handle/3]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(suggestions, _Request, Session) ->
    {ok, #{items => mfw_social:suggestions(Session)}};
handle(relation, Request, Session) ->
    {ok, mfw_social:relation(Session, username(Request))};
handle(follow, Request, Session) ->
    done(mfw_social:follow(Session, username(Request)));
handle(unfollow, Request, Session) ->
    done(mfw_social:unfollow(Session, username(Request)));
handle(blocks, _Request, Session) ->
    {ok, #{items => mfw_social:blocks(Session)}};
handle(block, Request, Session) ->
    done(mfw_social:block(Session, username(Request)));
handle(unblock, Request, Session) ->
    done(mfw_social:unblock(Session, username(Request))).

username(Request) ->
    cowboy_req:binding(username, Request).

done(ok) ->
    no_content.
