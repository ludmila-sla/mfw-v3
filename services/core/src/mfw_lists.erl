-module(mfw_lists).

-export([page/2, create/2, update/3, delete/2, books/3, add/3, remove/3, shared/2]).

-define(MAX_LISTS, 50).
-define(MAX_BOOKS, 100).
-define(PREVIEW, 4).

-spec page(mfw_auth:session(), cowboy_req:req()) -> map().
page(Session, Request) ->
    Filter = #{<<"userId">> => user_id(Session)},
    {Lists, Next} = mfw_page:run(<<"lists">>, Filter, <<"createdAt">>, Request),
    #{items => [view(List, Session) || List <- Lists], nextCursor => Next}.

-spec create(mfw_auth:session(), map()) -> map().
create(Session, #{<<"name">> := Name, <<"public">> := Public}) ->
    UserId = user_id(Session),
    mfw_db:count(<<"lists">>, #{<<"userId">> => UserId}) < ?MAX_LISTS
        orelse mfw_reply:stop(conflict),
    List = #{<<"_id">> => mfw_session:random_id(), <<"userId">> => UserId, <<"name">> => Name,
        <<"public">> => Public, <<"bookIds">> => [], <<"createdAt">> => mfw_clock:now_ms()},
    ok = mfw_db:insert(<<"lists">>, List),
    view(List, Session).

-spec update(mfw_auth:session(), binary(), map()) -> map().
update(Session, Id, #{<<"name">> := Name, <<"public">> := Public}) ->
    Update = #{<<"$set">> => #{<<"name">> => Name, <<"public">> => Public}},
    case mfw_db:modify(<<"lists">>, mine(Session, Id), Update) of
        {ok, List} -> view(List, Session);
        not_matched -> mfw_reply:stop(not_found)
    end.

-spec delete(mfw_auth:session(), binary()) -> ok.
delete(Session, Id) ->
    _ = own(Session, Id),
    _ = mfw_db:delete(<<"lists">>, mine(Session, Id)),
    ok.

-spec books(mfw_auth:session(), binary(), cowboy_req:req()) -> map().
books(Session, Id, Request) ->
    #{<<"bookIds">> := Ids} = own(Session, Id),
    Limit = mfw_input:query_int(Request, <<"limit">>, {1, 100}, 20),
    Offset = offset(mfw_input:query(Request, <<"cursor">>, 10)),
    Slice = lists:sublist(lists:nthtail(min(Offset, length(Ids)), Ids), Limit),
    Next =
        case Offset + Limit < length(Ids) of
            true -> integer_to_binary(Offset + Limit);
            false -> null
        end,
    #{items => ordered(Slice, Session), nextCursor => Next}.

-spec add(mfw_auth:session(), binary(), binary()) -> ok.
add(Session, Id, Slug) ->
    _ = own(Session, Id),
    #{<<"_id">> := BookId} = mfw_books:visible(Slug, Session),
    Filter = (mine(Session, Id))#{
        <<"bookIds">> => #{<<"$ne">> => BookId},
        iolist_to_binary([<<"bookIds.">>, integer_to_binary(?MAX_BOOKS - 1)]) =>
            #{<<"$exists">> => false}
    },
    case mfw_db:update(<<"lists">>, Filter, #{<<"$push">> => #{<<"bookIds">> => BookId}}) of
        1 ->
            ok;
        0 ->
            #{<<"bookIds">> := Ids} = own(Session, Id),
            lists:member(BookId, Ids) orelse mfw_reply:stop(conflict),
            ok
    end.

-spec remove(mfw_auth:session(), binary(), binary()) -> ok.
remove(Session, Id, Slug) ->
    _ = own(Session, Id),
    #{<<"_id">> := BookId} = mfw_reply:found(mfw_db:find_one(<<"books">>, #{<<"slug">> => Slug})),
    _ = mfw_db:update(<<"lists">>, mine(Session, Id),
        #{<<"$pull">> => #{<<"bookIds">> => BookId}}),
    ok.

-spec shared(mfw_auth:session(), binary()) -> map().
shared(Session, Id) ->
    #{<<"userId">> := OwnerId, <<"name">> := Name, <<"public">> := Public, <<"bookIds">> := Ids} =
        List = mfw_reply:found(mfw_db:find_one(<<"lists">>, #{<<"_id">> => Id})),
    Public orelse owned_by(List, Session) orelse mfw_reply:stop(not_found),
    #{<<"username">> := Username, <<"name">> := Owner} = mfw_reply:found(mfw_users:get(OwnerId)),
    #{id => Id, name => Name, public => Public,
        owner => #{username => Username, name => Owner}, books => ordered(Ids, Session)}.

view(#{<<"_id">> := Id, <<"name">> := Name, <<"public">> := Public, <<"bookIds">> := Ids}, Session) ->
    Books = ordered(Ids, Session),
    #{id => Id, name => Name, public => Public, bookCount => length(Books),
        preview => lists:sublist(Books, ?PREVIEW)}.

ordered(Ids, Session) ->
    Books = mfw_library:readable(Ids, Session),
    [element(2, map_get(Id, Books)) || Id <- Ids, is_map_key(Id, Books)].

own(Session, Id) ->
    mfw_reply:found(mfw_db:find_one(<<"lists">>, mine(Session, Id))).

mine(Session, Id) ->
    #{<<"_id">> => Id, <<"userId">> => user_id(Session)}.

owned_by(#{<<"userId">> := Id}, #{user := #{<<"_id">> := Id}}) -> true;
owned_by(_, _) -> false.

offset(undefined) ->
    0;
offset(Cursor) ->
    try binary_to_integer(Cursor) of
        N when N >= 0 -> N;
        _ -> mfw_reply:stop(validation_failed)
    catch
        error:badarg -> mfw_reply:stop(validation_failed)
    end.

user_id(#{user := #{<<"_id">> := Id}}) ->
    Id.
