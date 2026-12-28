-module(mfw_profile_handler).

-behaviour(mfw_handler).

-export([handle/3, author/1]).

-spec handle(atom(), cowboy_req:req(), mfw_auth:session()) -> mfw_handler:result().
handle(author, Request, _Session) ->
    case mfw_users:by_username(cowboy_req:binding(username, Request)) of
        undefined -> {error, not_found};
        User -> {ok, author(User)}
    end;
handle(update_profile, Request, #{user := #{<<"_id">> := Id} = User}) ->
    case maps:get(<<"username">>, User) =:= cowboy_req:binding(username, Request) of
        false ->
            {error, forbidden};
        true ->
            #{<<"name">> := Name, <<"bio">> := Bio} =
                mfw_input:body(Request, #{<<"name">> => {text, 1, 80}, <<"bio">> => {text, 0, 500}}),
            {ok, Updated} = mfw_users:set(Id, #{<<"name">> => Name, <<"bio">> => Bio}),
            {ok, author(Updated)}
    end;
handle(upload, Request, #{user := #{<<"_id">> := Id}}) ->
    Spec = #{<<"kind">> => {enum, [<<"avatar">>, <<"cover">>, <<"evidence">>]}, <<"contentType">> => {text, 1, 64},
        <<"size">> => {int, 0, 1000000000}},
    #{<<"kind">> := Kind, <<"contentType">> := Type, <<"size">> := Size} = mfw_input:body(Request, Spec),
    mfw_uploads:start(Id, Kind, Type, Size);
handle(set_avatar, Request, #{user := #{<<"_id">> := Id} = User}) ->
    #{<<"uploadId">> := UploadId} = mfw_input:body(Request, #{<<"uploadId">> => {text, 1, 64}}),
    Key = mfw_uploads:claim(Id, <<"avatar">>, UploadId),
    {ok, Updated} = mfw_users:set(Id, #{<<"avatar">> => Key}),
    ok = discard(User),
    {ok, author(Updated)};
handle(remove_avatar, _Request, #{user := #{<<"_id">> := Id} = User}) ->
    {ok, _} = mfw_users:unset(Id, <<"avatar">>),
    ok = discard(User),
    no_content.

discard(#{<<"avatar">> := Key}) ->
    mfw_s3:delete(Key);
discard(_) ->
    ok.

-spec author(map()) -> map().
author(#{<<"_id">> := Id, <<"username">> := Username, <<"name">> := Name} = User) ->
    (mfw_social:counts(Id))#{
        username => Username,
        name => Name,
        bio => maps:get(<<"bio">>, User, <<>>),
        avatarUrl =>
            case User of
                #{<<"avatar">> := Key} -> mfw_s3:view_url(Key);
                _ -> null
            end
    }.
