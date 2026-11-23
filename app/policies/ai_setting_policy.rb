# Configuração da IA e painel de consumo: somente administradores.
class AiSettingPolicy < ApplicationPolicy
  def show?
    @account_user.administrator?
  end

  def update?
    @account_user.administrator?
  end

  def test?
    @account_user.administrator?
  end

  %i[index? create? destroy?].each do |action|
    define_method(action) { @account_user.administrator? }
  end

  def usage?
    @account_user.administrator?
  end
end
