from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import AwareDatetime, BaseModel, EmailStr, Field, field_validator

NoteCategoryId = Literal[
    "an_uong", "ca_phe", "tham_quan", "luu_tru", "mua_sam", "canh_bao", "khac"
]


# ---------- Xác thực ----------
class RegisterIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    display_name: str | None = Field(default=None, max_length=60)

    @field_validator("display_name")
    @classmethod
    def _strip_name(cls, v: str | None) -> str | None:
        v = v.strip() if v else v
        return v or None


class LoginIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshIn(BaseModel):
    refresh_token: str = Field(min_length=1, max_length=2000)


class UserOut(BaseModel):
    id: str
    email: str
    display_name: str | None


class TokenOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int  
    user: UserOut


# ---------- Đồng bộ ghi chú ----------
class NoteSync(BaseModel):
    """Trạng thái đầy đủ của một ghi chú do máy khách gửi lên. Xóa = có deleted_at."""

    id: UUID
    category_id: NoteCategoryId
    journey_id: UUID | None = None
    title: str = Field(min_length=1, max_length=120)
    content: str | None = Field(default=None, max_length=5000)
    rating: int | None = Field(default=None, ge=1, le=5)
    is_public: bool = False
    lat: float = Field(ge=-90, le=90)
    lng: float = Field(ge=-180, le=180)
    created_at: AwareDatetime
    updated_at: AwareDatetime
    deleted_at: AwareDatetime | None = None

    @field_validator("title")
    @classmethod
    def _title_not_blank(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Tiêu đề không được để trống")
        return v


class NoteOut(BaseModel):
    id: UUID
    category_id: str
    journey_id: UUID | None
    title: str
    content: str | None
    rating: int | None
    is_public: bool
    lat: float
    lng: float
    created_at: datetime
    updated_at: datetime
    deleted_at: datetime | None
    server_updated_at: datetime

    @classmethod
    def from_row(cls, row) -> "NoteOut":
        return cls(**{name: row[name] for name in cls.model_fields})


class PushIn(BaseModel):
    notes: list[NoteSync] = Field(min_length=1, max_length=100)


class PushResult(BaseModel):
    id: UUID
    status: Literal["applied", "stale", "rejected"]
    server_note: NoteOut | None = None


class PushOut(BaseModel):
    results: list[PushResult]


class PullOut(BaseModel):
    items: list[NoteOut]
    next_cursor: str | None
    has_more: bool


class NearbyNote(BaseModel):
    """Ghi chú quanh một điểm. Cố ý không có user_id/email của chủ ghi chú."""

    id: UUID
    category_id: str
    title: str
    content: str | None
    rating: int | None
    lat: float
    lng: float
    distance_m: float
    is_mine: bool
    updated_at: datetime