-- PHP: dokładki do extra `lang.php` (LSP phpactor + phpcs + php-cs-fixer są już tam).
return {
  -- PHPStan — analiza statyczna (typy, nieistniejące metody, null), obok phpcs (styl).
  -- nvim-lint bierze `vendor/bin/phpstan` projektu, jeśli istnieje (liczone od cwd nvima —
  -- odpalaj nvim z korzenia projektu), inaczej globalny z masona. Bez `phpstan.neon`
  -- w projekcie leci poziom 0 (łagodnie); poziom i rozszerzenia frameworka ustawia projekt.
  {
    "mfussenegger/nvim-lint",
    opts = {
      linters_by_ft = {
        php = { "phpcs", "phpstan" }, -- lista nadpisuje tę z lang.php → phpcs trzeba powtórzyć
      },
    },
  },

  -- globalny fallback; ensure_installed jest rozszerzane (opts_extend), nie nadpisywane
  {
    "mason-org/mason.nvim",
    opts = {
      ensure_installed = { "phpstan" },
    },
  },
}
