# frozen_string_literal: true

# https://ddnexus.github.io/pagy/
Pagy::OPTIONS[:limit] = 20         # itens por pagina, por padrao
Pagy::OPTIONS[:client_limit] = 100 # maximo que o cliente pode pedir via ?limit=
Pagy::OPTIONS.freeze
