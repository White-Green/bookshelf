-- <: これは表層のstate
-- <: ここに普通にADTとしてstateを書いていく

structure Book where
    title : String

structure BookshelfState where
    books : List Book
