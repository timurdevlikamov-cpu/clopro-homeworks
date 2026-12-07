
import {
  to = yandex_storage_bucket.my_bucket
  id = "tdi-20261122"
}

resource "yandex_kms_symmetric_key" "bucket_key" {
  name              = "bucket-key"
  description       = "Ключ для шифрования бакета"
  default_algorithm = "AES_256"
  rotation_period   = "8760h" # раз в год
}

resource "yandex_resourcemanager_folder_iam_member" "kms_user" {
  folder_id = var.folder_id
  role      = "kms.keys.encrypterDecrypter"
  member    = "serviceAccount:${var.service_account_id}"
}

resource "yandex_storage_bucket" "my_bucket" {
  bucket = "tdi-20261122"

  # anonymous_access_flags

  server_side_encryption_configuration {
    rule {
      apply_server_side_encryption_by_default {
        kms_master_key_id = yandex_kms_symmetric_key.bucket_key.id
        sse_algorithm     = "aws:kms"
      }
    }
  }

  depends_on = [yandex_resourcemanager_folder_iam_member.kms_user]
}

# Повторная загрузка картинки для шифрации
resource "yandex_storage_object" "image" {
  bucket = yandex_storage_bucket.my_bucket.bucket
  key    = "image.jpg"
  source = "./image.jpg"
  acl    = "public-read"                        # для публичного доступа
}