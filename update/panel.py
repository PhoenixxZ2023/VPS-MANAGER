from flask import Flask, request, Response, redirect, url_for, g, session, jsonify
from datetime import datetime, timedelta
from functools import wraps
from html import escape, unescape
from html.parser import HTMLParser
from urllib.parse import quote
import subprocess
import shutil
import pwd
import grp
import stat
import os
import re
import json
import time
import hmac
import ipaddress
import hashlib
import secrets
import uuid
import base64
import fcntl
import tempfile
import threading
from contextlib import contextmanager
from datetime import date

# Interface web: texto de origem, PT-BR, ES e EN (tabulado).
_WEB_CATALOG = """
Idioma	Idioma	Idioma	Language
Aplicar idioma	Aplicar idioma	Aplicar idioma	Apply language
Abrir menú	Abrir menu	Abrir menú	Open menu
Acceso bloqueado temporalmente. Inténtalo de nuevo en unos minutos.	Acesso bloqueado temporariamente. Tente novamente em alguns minutos.	Acceso bloqueado temporalmente. Inténtalo de nuevo en unos minutos.	Access temporarily locked. Try again in a few minutes.
Actualizar	Atualizar	Actualizar	Refresh
Administración VPS	Administração da VPS	Administración VPS	VPS management
Apariencia	Aparência	Apariencia	Appearance
Atalhos	Atalhos	Accesos rápidos	Shortcuts
Ativo há {0}	Ativo há {0}	Activo desde hace {0}	Up for {0}
Atualizar	Atualizar	Actualizar	Refresh
Atualizar status	Atualizar status	Actualizar estado	Refresh status
Ações	Ações	Acciones	Actions
Ações: {0}	Ações: {0}	Acciones: {0}	Actions: {0}
Aún no hay cuentas V2Ray creadas desde el panel.	Ainda não há contas V2Ray criadas pelo painel.	Aún no hay cuentas V2Ray creadas desde el panel.	No V2Ray accounts have been created in the panel yet.
Bloqueadas	Bloqueadas	Bloqueadas	Blocked
Bloqueado	Bloqueado	Bloqueado	Blocked
BLOQUEADO	BLOQUEADO	BLOQUEADO	BLOCKED
BLOQUEADA	BLOQUEADA	BLOQUEADA	BLOCKED
Bloquear	Bloquear	Bloquear	Block
Desbloquear	Desbloquear	Desbloquear	Unblock
Bot oficial	Bot oficial	Bot oficial	Official bot
Bot oficial do VPS-MANAGER	Bot oficial do VPS-MANAGER	Bot oficial de VPS-MANAGER	Official VPS-MANAGER bot
Buscar conta SSH ou Xray…	Buscar conta SSH ou Xray…	Buscar cuenta SSH o Xray…	Search SSH or Xray accounts…
Cambiar contraseña	Alterar senha	Cambiar contraseña	Change password
Cambiar contraseña del panel	Alterar senha do painel	Cambiar contraseña del panel	Change panel password
Cambiar tema	Alterar tema	Cambiar tema	Change theme
Cancelar	Cancelar	Cancelar	Cancel
Carregando serviços…	Carregando serviços…	Cargando servicios…	Loading services…
Cerrar	Fechar	Cerrar	Close
Cerrar menú	Fechar menu	Cerrar menú	Close menu
Cerrar sesión	Encerrar sessão	Cerrar sesión	Log out
Claro	Claro	Claro	Light
Conexões	Conexões	Conexiones	Connections
Conexões e portas	Conexões e portas	Conexiones y puertos	Connections and ports
Consultando…	Consultando…	Consultando…	Checking…
Contas SSH	Contas SSH	Cuentas SSH	SSH accounts
Contraseña	Senha	Contraseña	Password
Contraseña actual	Senha atual	Contraseña actual	Current password
Copiar enlace	Copiar link	Copiar enlace	Copy link
Copiar texto	Copiar texto	Copiar texto	Copy text
Creada	Criada	Creada	Created
Creadas hoy	Criadas hoje	Creadas hoy	Created today
Crear SSH	Criar SSH	Crear SSH	Create SSH
Crear cuenta	Criar conta	Crear cuenta	Create account
Crear cuenta SSH	Criar conta SSH	Crear cuenta SSH	Create SSH account
Crear cuenta V2Ray	Criar conta V2Ray	Crear cuenta V2Ray	Create V2Ray account
Créditos disponibles	Créditos disponíveis	Créditos disponibles	Available credits
Cuentas	Contas	Cuentas	Accounts
Cuentas V2Ray	Contas V2Ray	Cuentas V2Ray	V2Ray accounts
DISCO	DISCO	DISCO	DISK
Dados	Dados	Datos	Details
Datos para el cliente{0}	Dados para o cliente{0}	Datos para el cliente{0}	Client details{0}
Demasiados intentos	Muitas tentativas	Demasiados intentos	Too many attempts
Días a sumar	Dias a adicionar	Días a sumar	Days to add
Días de duración	Dias de validade	Días de duración	Validity in days
Días restantes (exactos)	Dias restantes (exatos)	Días restantes (exactos)	Days remaining (exact)
(dejar vacío = no cambiar)	(deixe em branco para manter)	(dejar vacío = no cambiar)	(leave blank to keep unchanged)
Editar	Editar	Editar	Edit
Editar cuenta SSH	Editar conta SSH	Editar cuenta SSH	Edit SSH account
Encerrando sessão…	Encerrando sessão…	Cerrando sesión…	Logging out…
Enlace	Link	Enlace	Link
Entrando…	Entrando…	Iniciando sesión…	Signing in…
Entrar	Entrar	Entrar	Sign in
Enviado (TX)	Enviado (TX)	Enviado (TX)	Sent (TX)
Estado observado dentro da VPS. Uma porta em escuta não garante acesso pela internet.	Estado observado dentro da VPS. Uma porta em escuta não garante acesso pela internet.	Estado observado dentro de la VPS. Un puerto en escucha no garantiza acceso desde Internet.	Status observed inside the VPS. A listening port does not guarantee Internet access.
Excluir	Excluir	Eliminar	Delete
Excluir conta	Excluir conta	Eliminar cuenta	Delete account
Excluir conta SSH?	Excluir conta SSH?	¿Eliminar cuenta SSH?	Delete SSH account?
A conta	A conta	La cuenta	The account
perderá o acesso SSH. Esta ação não pode ser desfeita.	perderá o acesso SSH. Esta ação não pode ser desfeita.	perderá el acceso SSH. Esta acción no se puede deshacer.	will lose SSH access. This action cannot be undone.
Gerencia contas SSH e Xray pelo Telegram.	Gerencia contas SSH e Xray pelo Telegram.	Gestiona cuentas SSH y Xray desde Telegram.	Manages SSH and Xray accounts through Telegram.
Guardar	Salvar	Guardar	Save
Guardar cambios	Salvar alterações	Guardar cambios	Save changes
Iniciar sesión	Entrar	Iniciar sesión	Sign in
Lista de contas SSH	Lista de contas SSH	Lista de cuentas SSH	SSH account list
Load average	Carga média	Load average	Load average
Los contadores son acumulados desde el arranque del sistema. La vista se actualiza sola cada 5 s.	Os contadores acumulam desde a inicialização. A tela atualiza a cada 5 s.	Los contadores son acumulados desde el arranque del sistema. La vista se actualiza sola cada 5 s.	Counters are cumulative since boot. This view updates every 5 seconds.
Límite de conexiones	Limite de conexões	Límite de conexiones	Connection limit
Menú	Menu	Menú	Menu
Monitor del VPS	Monitor da VPS	Monitor del VPS	VPS monitor
Mostrar	Mostrar	Mostrar	Show
Ocultar	Ocultar	Ocultar	Hide
Mínimo 6 caracteres, sin espacios	Mínimo de 6 caracteres, sem espaços	Mínimo 6 caracteres, sin espacios	At least 6 characters, no spaces
Navegación	Navegação	Navegación	Navigation
Nenhuma conta SSH cadastrada.	Nenhuma conta SSH cadastrada.	No hay cuentas SSH registradas.	No SSH accounts registered.
No hay revendedores registrados.	Não há revendedores cadastrados.	No hay revendedores registrados.	No resellers registered.
No se pudo completar	Não foi possível concluir	No se pudo completar	Could not complete
No se pudo generar el QR (enlace demasiado largo). Usa el botón de copiar.	Não foi possível gerar o QR (link muito longo). Use o botão de copiar.	No se pudo generar el QR (enlace demasiado largo). Usa el botón de copiar.	Could not generate the QR code (link too long). Use the copy button.
Nombre descriptivo	Nome descritivo	Nombre descriptivo	Display name
Nueva contraseña	Nova senha	Nueva contraseña	New password
Opcional	Opcional	Opcional	Optional
Oscuro	Escuro	Oscuro	Dark
Panel de administración VPS	Painel de administração da VPS	Panel de administración VPS	VPS administration panel
Papel	Papel	Papel	Paper
Para instalar, atualizar, ligar ou desligar:	Para instalar, atualizar, ligar ou desligar:	Para instalar, actualizar, activar o desactivar:	To install, update, start or stop:
Protocolo	Protocolo	Protocolo	Protocol
RESELLER	REVENDEDOR	RESELLER	RESELLER
Recibido (RX)	Recebido (RX)	Recibido (RX)	Received (RX)
Renovar	Renovar	Renovar	Renew
Repetir nueva contraseña	Repetir nova senha	Repetir nueva contraseña	Repeat new password
Revendedores	Revendedores	Revendedores	Resellers
Se guarda con hash PBKDF2-SHA256 en el servidor (nunca en texto plano).	A senha é salva com hash PBKDF2-SHA256 no servidor, nunca em texto puro.	Se guarda con hash PBKDF2-SHA256 en el servidor (nunca en texto plano).	The password is stored on the server as a PBKDF2-SHA256 hash, never as plain text.
Sesión:	Sessão:	Sesión:	Session:
Sistema	Sistema	Sistema	System
Tema	Tema	Tema	Theme
Todos os direitos reservados	Todos os direitos reservados	Todos los derechos reservados	All rights reserved
Tráfico de red (total)	Tráfego de rede (total)	Tráfico de red (total)	Total network traffic
Uptime	Tempo ativo	Uptime	Uptime
Uso de CPU	Uso de CPU	Uso de CPU	CPU usage
Uso de RAM	Uso de RAM	Uso de RAM	RAM usage
Uso de disco	Uso de disco	Uso de disco	Disk usage
Uso de recursos	Uso de recursos	Uso de recursos	Resource usage
Usuario	Usuário	Usuario	Username
Usuários SSH	Usuários SSH	Usuarios SSH	SSH users
Validade	Validade	Validez	Validity
Vence	Vence	Vence	Expires
Vencidas	Vencidas	Vencidas	Expired
Visão geral	Visão geral	Vista general	Overview
Volver al panel	Voltar ao painel	Volver al panel	Back to panel
días	dias	días	days
ej: carlos	ex.: carlos	ej: carlos	e.g. carlos
usuario	usuário	usuario	username
Últimos 7 días	Últimos 7 dias	Últimos 7 días	Last 7 days
＋ Crear V2Ray	＋ Criar V2Ray	＋ Crear V2Ray	＋ Create V2Ray
＋ Criar SSH	＋ Criar SSH	＋ Crear SSH	＋ Create SSH
＋ Criar V2Ray	＋ Criar V2Ray	＋ Crear V2Ray	＋ Create V2Ray
ACTIVO	ATIVO	ACTIVO	ACTIVE
INACTIVO	INATIVO	INACTIVO	INACTIVE
ACTIVA	ATIVA	ACTIVA	ACTIVE
VENCIDA	VENCIDA	VENCIDA	EXPIRED
EXPIRADO	EXPIRADO	EXPIRADO	EXPIRED
CLIENTE	CLIENTE	CLIENTE	CLIENT
DEMO	TESTE	DEMO	TRIAL
Ilimitado	Ilimitado	Ilimitado	Unlimited
Sin vencimiento · no registrada en Xray	Sem vencimento · não cadastrada no Xray	Sin vencimiento · no registrada en Xray	No expiration · not registered in Xray
Sin vencimiento	Sem vencimento	Sin vencimiento	No expiration
sin vencimiento	sem vencimento	sin vencimiento	no expiration
{0} Días	{0} dias	{0} Días	{0} days
{0} DÍA	{0} DIA	{0} DÍA	{0} DAY
{0} DÍAS	{0} DIAS	{0} DÍAS	{0} DAYS
Puerto {0}	Porta {0}	Puerto {0}	Port {0}
3 a 32 caracteres: minúsculas, números, _ o -	3 a 32 caracteres: minúsculas, números, _ ou -	3 a 32 caracteres: minúsculas, números, _ o -	3 to 32 characters: lowercase letters, digits, _ or -
Sessão encerrada.	Sessão encerrada.	Sesión cerrada.	Signed out.
Sessão encerrada. Entre novamente.	Sessão encerrada. Entre novamente.	Sesión cerrada. Inicia sesión de nuevo.	Session ended. Sign in again.
Sessão inválida. Reabra o painel e tente novamente.	Sessão inválida. Reabra o painel e tente novamente.	Sesión inválida. Vuelve a abrir el panel e inténtalo de nuevo.	Invalid session. Reopen the panel and try again.
Sesión inválida. Recarga el panel e inténtalo de nuevo.	Sessão inválida. Recarregue o painel e tente novamente.	Sesión inválida. Recarga el panel e inténtalo de nuevo.	Invalid session. Reload the panel and try again.
Usuario o contraseña incorrectos.	Usuário ou senha incorretos.	Usuario o contraseña incorrectos.	Incorrect username or password.
Tu sesión expiró. Inicia sesión de nuevo.	Sua sessão expirou. Entre novamente.	Tu sesión expiró. Inicia sesión de nuevo.	Your session expired. Sign in again.
Bem-vindo ao painel.	Bem-vindo ao painel.	Bienvenido al panel.	Welcome to the panel.
Bot oficial não instalado	Bot oficial não instalado	Bot oficial no instalado	Official bot is not installed
Status indisponível	Status indisponível	Estado no disponible	Status unavailable
A unidade pertence a outro bot	A unidade pertence a outro bot	La unidad pertenece a otro bot	The service belongs to a different bot
Ativo	Ativo	Activo	Active
Parado	Parado	Detenido	Stopped
Falhou	Falhou	Falló	Failed
Iniciando	Iniciando	Iniciando	Starting
Encerrando	Encerrando	Deteniendo	Stopping
Copiado!	Copiado!	¡Copiado!	Copied!
Não copiou	Não copiou	No se copió	Not copied
Buscando IP…	Buscando IP…	Buscando IP…	Looking up IP…
IP indisponível	IP indisponível	IP no disponible	IP unavailable
Não foi possível carregar os serviços. Toque em Atualizar.	Não foi possível carregar os serviços. Toque em Atualizar.	No se pudieron cargar los servicios. Pulsa Actualizar.	Could not load services. Tap Refresh.
Excluindo…	Excluindo…	Eliminando…	Deleting…
Não consegui confirmar a exclusão. Confira a conta antes de tentar novamente.	Não consegui confirmar a exclusão. Confira a conta antes de tentar novamente.	No se pudo confirmar la eliminación. Revisa la cuenta antes de intentarlo de nuevo.	Could not confirm deletion. Check the account before trying again.
Estado indisponível	Estado indisponível	Estado no disponible	Status unavailable
A conta '{0}' tem sessões ou processos ativos. Encerre-os e tente novamente.	A conta '{0}' tem sessões ou processos ativos. Encerre-os e tente novamente.	La cuenta '{0}' tiene sesiones o procesos activos. Ciérralos y vuelve a intentarlo.	Account '{0}' has active sessions or processes. Stop them and try again.
O sistema não confirmou a exclusão de '{0}' (código {1}). Consulte o log do painel.	O sistema não confirmou a exclusão de '{0}' (código {1}). Consulte o log do painel.	El sistema no confirmó la eliminación de '{0}' (código {1}). Consulta el registro del panel.	The system did not confirm deletion of '{0}' (code {1}). Check the panel log.
Não foi possível confirmar se a conta '{0}' foi excluída. Consulte o log do painel.	Não foi possível confirmar se a conta '{0}' foi excluída. Consulte o log do painel.	No se pudo confirmar si se eliminó la cuenta '{0}'. Consulta el registro del panel.	Could not confirm whether '{0}' was deleted. Check the panel log.
A conta '{0}' ainda existe. Nenhum cadastro do painel foi removido.	A conta '{0}' ainda existe. Nenhum cadastro do painel foi removido.	La cuenta '{0}' aún existe. No se eliminó ningún registro del panel.	Account '{0}' still exists. No panel records were removed.
Conta '{0}' excluída, mas há pendências na limpeza. Consulte o log do painel.	Conta '{0}' excluída, mas há pendências na limpeza. Consulte o log do painel.	Cuenta '{0}' eliminada, pero hay tareas de limpieza pendientes. Consulta el registro del panel.	Account '{0}' deleted, but cleanup is still pending. Check the panel log.
Conta '{0}' excluída.	Conta '{0}' excluída.	Cuenta '{0}' eliminada.	Account '{0}' deleted.
Esta conta não existe ou não é gerenciada pelo painel.	Esta conta não existe ou não é gerenciada pelo painel.	Esta cuenta no existe o no está gestionada por el panel.	This account does not exist or is not managed by the panel.
Acción no permitida o usuario inexistente.	Ação não permitida ou usuário inexistente.	Acción no permitida o usuario inexistente.	Action not permitted or user not found.
Usuario inválido: usa 3 a 32 caracteres en minúsculas, números, _ o -.	Usuário inválido: use 3 a 32 caracteres minúsculos, números, _ ou -.	Usuario inválido: usa 3 a 32 caracteres en minúsculas, números, _ o -.	Invalid username: use 3–32 lowercase letters, digits, _ or -.
La contraseña debe tener entre 4 y 64 caracteres, sin saltos de línea.	A senha deve ter de 4 a 64 caracteres, sem quebra de linha.	La contraseña debe tener entre 4 y 64 caracteres, sin saltos de línea.	The password must contain 4 to 64 characters without line breaks.
Los días deben ser un número entre 1 y 3650.	Informe um número de dias entre 1 e 3650.	Los días deben ser un número entre 1 y 3650.	Enter a number of days between 1 and 3650.
Los días deben estar entre 1 y 3650.	Informe um número de dias entre 1 e 3650.	Los días deben estar entre 1 y 3650.	Enter a number of days between 1 and 3650.
El límite de conexiones debe ser un número entre 1 y 1000.	O limite de conexões deve ficar entre 1 e 1000.	El límite de conexiones debe ser un número entre 1 y 1000.	The connection limit must be between 1 and 1000.
El usuario '{0}' ya existe en el sistema.	O usuário '{0}' já existe no sistema.	El usuario '{0}' ya existe en el sistema.	User '{0}' already exists on the system.
No se pudo crear el usuario: {0}	Não foi possível criar o usuário: {0}	No se pudo crear el usuario: {0}	Could not create user: {0}
No se pudo asignar la contraseña: {0}	Não foi possível definir a senha: {0}	No se pudo asignar la contraseña: {0}	Could not set the password: {0}
Usuario SSH '{0}' creado con éxito{1}. Copia los datos abajo.	Usuário SSH '{0}' criado com sucesso{1}. Copie os dados abaixo.	Usuario SSH '{0}' creado con éxito{1}. Copia los datos abajo.	SSH user '{0}' created{1}. Copy the details below.
Usuario '{0}' bloqueado.	Usuário '{0}' bloqueado.	Usuario '{0}' bloqueado.	User '{0}' blocked.
Usuario '{0}' desbloqueado.	Usuário '{0}' desbloqueado.	Usuario '{0}' desbloqueado.	User '{0}' unblocked.
Usuario '{0}' renovado: +30 días (vence {1}).	Usuário '{0}' renovado: +30 dias (vence em {1}).	Usuario '{0}' renovado: +30 días (vence {1}).	User '{0}' renewed for 30 more days (expires {1}).
Usuario inexistente o no gestionable.	Usuário inexistente ou não gerenciado pelo painel.	Usuario inexistente o no gestionable.	User not found or not managed by this panel.
No se pudo cambiar la contraseña: {0}	Não foi possível alterar a senha: {0}	No se pudo cambiar la contraseña: {0}	Could not change the password: {0}
No se pudo cambiar la expiración: {0}	Não foi possível alterar o vencimento: {0}	No se pudo cambiar la expiración: {0}	Could not change the expiration: {0}
No se pudo guardar el límite: {0}	Não foi possível salvar o limite: {0}	No se pudo guardar el límite: {0}	Could not save the limit: {0}
No se modificó ningún campo.	Nenhum campo foi alterado.	No se modificó ningún campo.	No fields changed.
Usuario '{0}' actualizado: {1}.	Usuário '{0}' atualizado: {1}.	Usuario '{0}' actualizado: {1}.	User '{0}' updated: {1}.
La contraseña actual no es correcta.	A senha atual está incorreta.	La contraseña actual no es correcta.	The current password is incorrect.
La nueva contraseña debe tener entre 6 y 256 caracteres.	A nova senha deve ter de 6 a 256 caracteres.	La nueva contraseña debe tener entre 6 y 256 caracteres.	The new password must contain 6 to 256 characters.
La nueva contraseña no puede contener espacios ni caracteres de control.	A nova senha não pode conter espaços nem caracteres de controle.	La nueva contraseña no puede contener espacios ni caracteres de control.	The new password cannot contain spaces or control characters.
La nueva contraseña y la confirmación no coinciden.	A nova senha e a confirmação não coincidem.	La nueva contraseña y la confirmación no coinciden.	The new password and confirmation do not match.
La nueva contraseña debe ser distinta a la actual.	A nova senha deve ser diferente da atual.	La nueva contraseña debe ser distinta a la actual.	The new password must differ from the current one.
No se pudo guardar la nueva contraseña: {0}	Não foi possível salvar a nova senha: {0}	No se pudo guardar la nueva contraseña: {0}	Could not save the new password: {0}
Contraseña del panel actualizada (guardada con hash).	Senha do painel alterada e salva com hash.	Contraseña del panel actualizada (guardada con hash).	Panel password updated and stored as a hash.
Cuenta V2Ray no encontrada.	Conta V2Ray não encontrada.	Cuenta V2Ray no encontrada.	V2Ray account not found.
UUID inválido.	UUID inválido.	UUID inválido.	Invalid UUID.
Cuenta V2Ray eliminada del panel y de Xray.	Conta V2Ray removida do painel e do Xray.	Cuenta V2Ray eliminada del panel y de Xray.	V2Ray account removed from the panel and Xray.
Cuenta renovada hasta {0}.	Conta renovada até {0}.	Cuenta renovada hasta {0}.	Account renewed until {0}.
No se pudo guardar la renovación: {0}	Não foi possível salvar a renovação: {0}	No se pudo guardar la renovación: {0}	Could not save the renewal: {0}
No se pudo reactivar la cuenta en Xray: {0}	Não foi possível reativar a conta no Xray: {0}	No se pudo reactivar la cuenta en Xray: {0}	Could not reactivate the account in Xray: {0}
Nombre inválido: usa hasta 40 caracteres (letras, números, espacio, . _ -).	Nome inválido: use até 40 caracteres (letras, números, espaço, . _ -).	Nombre inválido: usa hasta 40 caracteres (letras, números, espacio, . _ -).	Invalid name: use up to 40 characters (letters, digits, spaces, . _ -).
No se pudo obtener el dominio o la IP del servidor.	Não foi possível obter o domínio ou o IP da VPS.	No se pudo obtener el dominio o la IP del servidor.	Could not determine the server domain or IP.
Ya existe una cuenta {0} llamada '{1}'.	Já existe uma conta {0} chamada '{1}'.	Ya existe una cuenta {0} llamada '{1}'.	A {0} account named '{1}' already exists.
No se pudo registrar la cuenta en Xray: {0}	Não foi possível cadastrar a conta no Xray: {0}	No se pudo registrar la cuenta en Xray: {0}	Could not register the account in Xray: {0}
No se pudo guardar la cuenta V2Ray: {0}	Não foi possível salvar a conta V2Ray: {0}	No se pudo guardar la cuenta V2Ray: {0}	Could not save the V2Ray account: {0}
Cuenta {0} '{1}' creada y activa en Xray hasta {2}.	Conta {0} '{1}' criada e ativa no Xray até {2}.	Cuenta {0} '{1}' creada y activa en Xray hasta {2}.	{0} account '{1}' created and active in Xray until {2}.
No se pudo quitar la cuenta de Xray (no se borró): {0}	Não foi possível remover a conta do Xray. A conta foi mantida: {0}	No se pudo quitar la cuenta de Xray (no se borró): {0}	Could not remove the account from Xray. The account was kept: {0}
Vencimiento actualizado a {0}, pero la cuenta sigue BLOQUEADA: desbloquéala para que conecte.	Vencimento atualizado para {0}, mas a conta segue BLOQUEADA: desbloqueie para voltar a conectar.	Vencimiento actualizado a {0}, pero la cuenta sigue BLOQUEADA: desbloquéala para que conecte.	Expiration updated to {0}, but the account is still BLOCKED. Unblock it to restore access.
Cuenta antigua que nunca estuvo en Xray: elimínala y créala de nuevo.	Conta antiga que nunca esteve no Xray: exclua e crie de novo.	Cuenta antigua que nunca estuvo en Xray: elimínala y créala de nuevo.	Old account never registered in Xray. Delete it and create it again.
No se pudo cambiar el estado en Xray (sin cambios): {0}	Não foi possível mudar o estado no Xray. Nenhuma alteração feita: {0}	No se pudo cambiar el estado en Xray (sin cambios): {0}	Could not change the Xray status. Nothing changed: {0}
¿Eliminar esta cuenta? También se quitará del servidor Xray y dejará de conectar.	Excluir esta conta? Ela também será removida do Xray e perderá o acesso.	¿Eliminar esta cuenta? También se quitará del servidor Xray y dejará de conectar.	Delete this account? It will also be removed from Xray and lose access.
¿Bloquear esta cuenta? Dejará de conectar hasta que la desbloquees.	Bloquear esta conta? Ela perderá o acesso até ser desbloqueada.	¿Bloquear esta cuenta? Dejará de conectar hasta que la desbloquees.	Block this account? It will lose access until unblocked.
Eliminar	Excluir	Eliminar	Delete
Panel	Painel	Panel	Dashboard
Error	Erro	Error	Error
Expirado	Expirado	Expirado	Expired
Online	Online	En línea	Online
ONLINE	ONLINE	EN LÍNEA	ONLINE
OFFLINE	OFFLINE	DESCONECTADO	OFFLINE
© {0} Todos os direitos reservados	© {0} Todos os direitos reservados	© {0} Todos los derechos reservados	© {0} All rights reserved
DATOS DE ACCESO SSH	DADOS DE ACESSO SSH	DATOS DE ACCESO SSH	SSH ACCESS DETAILS
Puerto	Porta	Puerto	Port
Clave	Senha	Clave	Password
Límite	Limite	Límite	Limit
(la contraseña que configuraste)	(a senha que você configurou)	(la contraseña que configuraste)	(the password you configured)
{0} conexión(es)	{0} conexão(ões)	{0} conexión(es)	{0} connection(s)
Conexiones	Conexões	Conexiones	Connections
{0} Cerrar sesión	{0} Encerrar sessão	{0} Cerrar sesión	{0} Log out
Límite	Limite	Límite	Limit
Cuenta bloqueada: ya no puede conectar.	Conta bloqueada: não pode mais conectar.	Cuenta bloqueada: ya no puede conectar.	Account blocked: it can no longer connect.
Cuenta desbloqueada pero VENCIDA: renuévala para activarla.	Conta desbloqueada, mas VENCIDA: renove para ativar.	Cuenta desbloqueada pero VENCIDA: renuévala para activarla.	Account unblocked but EXPIRED. Renew it to activate it.
Cuenta desbloqueada y activa en Xray.	Conta desbloqueada e ativa no Xray.	Cuenta desbloqueada y activa en Xray.	Account unblocked and active in Xray.
CPU · load {0}	CPU · carga {0}	CPU · carga {0}	CPU · load {0}
Disco ·	Disco ·	Disco ·	Disk ·
Monitor VPS	Monitor da VPS	Monitor de VPS	VPS monitor
sem registro	sem registro	sin registro	not registered
"""
# The panel is installed as one pinned file. Keep the catalog bundled here.
WEB_LANGUAGES = {"pt-BR": "Português (Brasil)", "es": "Español", "en": "English"}
WEB_LANGUAGE_COOKIE = "vps_web_language"
_WEB_TEXT = {}
_WEB_TEMPLATES = []
for row in _WEB_CATALOG.strip().splitlines():
    source, pt, es, en = row.split("\t")
    translations = {"pt-BR": pt, "es": es, "en": en}
    if "{" not in source:
        _WEB_TEXT[source] = translations
    else:
        source_pattern = re.escape(source)
        indexes = [int(i) for i in re.findall(r"\{([0-9]+)\}", source)]
        for index in indexes:
            source_pattern = source_pattern.replace(re.escape("{" + str(index) + "}"), f"(?P<p{index}>.*?)")
        _WEB_TEMPLATES.append((re.compile(source_pattern, re.DOTALL), indexes, translations))
_WEB_TEMPLATES.sort(key=lambda item: len(item[0].pattern), reverse=True)


def panel_locale():
    lang = request.cookies.get(WEB_LANGUAGE_COOKIE, "pt-BR")
    return lang if lang in WEB_LANGUAGES else "pt-BR"


def panel_text(source, language=None):
    language = language or panel_locale()
    if source in _WEB_TEXT:
        return _WEB_TEXT[source].get(language, source)
    for pattern, indexes, labels in _WEB_TEMPLATES:
        match = pattern.fullmatch(source)
        if match:
            values = [""] * (max(indexes) + 1)
            for index in indexes:
                values[index] = match[f"p{index}"]
            return labels[language].format(*values)
    return source


class PanelMarkup(HTMLParser):
    # Never translate usernames, copy payloads, scripts, CSS or SVG markup.
    _raw = {"script", "style"}
    _skip = {"script", "style", "svg", "textarea", "code"}
    _void = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link",
             "meta", "param", "source", "track", "wbr"}
    _attrs = re.compile(r"""(?P<k>[^\s=<>/]+)(?P<eq>\s*=\s*)(?P<v>"[^"]*"|'[^']*'|[^\s>]+)""")
    _labels = {"aria-label", "placeholder", "title", "alt", "data-confirm", "data-session-form"}

    def __init__(self, lang):
        super().__init__(convert_charrefs=True)
        self.lang, self.parts, self.stack = lang, [], []

    def handle_decl(self, decl):
        self.parts.append("<!" + decl + ">")

    def handle_comment(self, data):
        self.parts.append("<!--" + data + "-->")

    def _start(self, tag, attrs, closed):
        parent_skip = bool(self.stack and self.stack[-1][1])
        skip = parent_skip or tag in self._skip or dict(attrs).get("translate") == "no"
        raw = self.get_starttag_text()
        if not skip:
            head = re.match(r"<[^\s/>]+", raw).end()
            def attribute(match):
                if match["k"].lower() not in self._labels:
                    return match[0]
                v = match["v"]
                original = unescape(v[1:-1] if v[:1] in ("'", '"') else v)
                label = panel_text(original, self.lang)
                return match[0] if label == original else match["k"] + match["eq"] + '"' + escape(label, quote=True) + '"'
            raw = raw[:head] + self._attrs.sub(attribute, raw[head:])
        self.parts.append(raw)
        if not closed and tag not in self._void:
            self.stack.append((tag, skip))

    def handle_starttag(self, tag, attrs):
        self._start(tag, attrs, False)

    def handle_startendtag(self, tag, attrs):
        self._start(tag, attrs, True)

    def handle_endtag(self, tag):
        for idx in range(len(self.stack) - 1, -1, -1):
            if self.stack[idx][0] == tag:
                del self.stack[idx:]
                break
        self.parts.append("</" + tag + ">")

    def handle_data(self, data):
        if self.stack and self.stack[-1][0] in self._raw:
            self.parts.append(data)
            return
        trimmed = data.strip()
        if trimmed and not (self.stack and self.stack[-1][1]):
            translated = panel_text(trimmed, self.lang)
            if translated != trimmed:
                start = len(data) - len(data.lstrip())
                data = data[:start] + translated + data[start + len(trimmed):]
        self.parts.append(escape(data, quote=False))


def panel_html(source, language=None):
    parser = PanelMarkup(language or panel_locale())
    parser.feed(source)
    parser.close()
    return "".join(parser.parts)


app = Flask(__name__)


@app.after_request
def _language_headers(resp):
    resp.headers["Content-Language"] = panel_locale()
    if resp.mimetype == "text/html" and not resp.direct_passthrough:
        resp.set_data(panel_html(resp.get_data(as_text=True)))
    return resp

app.config["MAX_CONTENT_LENGTH"] = 16 * 1024  # los formularios son pequeños

# ──────────────────────────────────────────────────────────────
#  CONFIGURACIÓN  (se recomienda definir PANEL_USER / PANEL_PASS
#  como variables de entorno en vez de dejarlos en el código)
# ──────────────────────────────────────────────────────────────
# Valores iniciales solo si aún no hay archivo de auth hasheado
_DEFAULT_USER = os.environ.get("PANEL_USER", "")
_DEFAULT_PASS = os.environ.get("PANEL_PASS", "")
HOST = os.environ.get("PANEL_HOST", "0.0.0.0")   # usa 127.0.0.1 si pones Nginx delante
PORT = int(os.environ.get("PANEL_PORT", "8181"))

BASE_DIR = "/etc/vps-manager"
BOT_DIR = os.path.join(BASE_DIR, "telegram_bot")
V2_FILE = os.path.join(BASE_DIR, "v2ray_users.json")
V2_LOCK_FILE = os.path.join(BASE_DIR, ".v2ray.lock")
# Config real de Xray (la misma que usan vmess.sh / vless.sh)
XRAY_CONFIG = os.environ.get("XRAY_CONFIG", "/usr/local/etc/xray/config.json")
XRAY_BIN = os.environ.get("XRAY_BIN") or shutil.which("xray") or "/usr/local/bin/xray"
XRAY_SERVICE = os.environ.get("XRAY_SERVICE", "xray")
V2_EXPIRY_CHECK_SECS = 60
AUDIT_FILE = os.path.join(BASE_DIR, "panel_audit.log")
AUTH_FILE = os.path.join(BASE_DIR, "panel_auth.json")
SSHD_CONFIG = "/etc/ssh/sshd_config"

# Compatibilidad: código antiguo referenciaba USER/PASS
USER = _DEFAULT_USER
PASS = _DEFAULT_PASS

# ── Auth hasheada (PBKDF2-SHA256) ─────────────────────────────
_PBKDF2_ITERS = 200_000


def _hash_password(password: str) -> str:
    """Devuelve 'pbkdf2_sha256$iters$salt_b64$hash_b64' (nunca texto plano)."""
    salt = secrets.token_bytes(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, _PBKDF2_ITERS)
    return "pbkdf2_sha256$%d$%s$%s" % (
        _PBKDF2_ITERS,
        base64.b64encode(salt).decode("ascii"),
        base64.b64encode(dk).decode("ascii"),
    )


def _verify_password(password: str, stored: str) -> bool:
    """Verifica PBKDF2 con parâmetros limitados para rejeitar hashes malformados."""
    if not stored:
        return False
    if stored.startswith("pbkdf2_sha256$"):
        try:
            algorithm, iters_s, salt_b64, hash_b64 = stored.split("$", 3)
            if algorithm != "pbkdf2_sha256" or not iters_s.isascii() or not iters_s.isdigit():
                return False
            iters = int(iters_s)
            # Impede que um arquivo adulterado force custo de CPU arbitrariamente alto.
            if not 100_000 <= iters <= 1_000_000:
                return False
            salt = base64.b64decode(salt_b64.encode("ascii"), validate=True)
            expected = base64.b64decode(hash_b64.encode("ascii"), validate=True)
            if len(salt) != 16 or len(expected) != 32:
                return False
            dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iters, dklen=32)
            return hmac.compare_digest(dk, expected)
        except (ValueError, TypeError, UnicodeError):
            return False
    # Legado: texto plano (solo hasta migrar)
    return hmac.compare_digest(password.encode("utf-8"), stored.encode("utf-8"))


def _load_auth_file():
    """Lê credenciais de um arquivo regular pequeno, sem seguir links simbólicos."""
    fd = None
    try:
        flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(AUTH_FILE, flags)
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_size > 4096:
            return None
        with os.fdopen(fd, "r", encoding="utf-8") as f:
            fd = None
            data = json.load(f)
        if isinstance(data, dict) and data.get("user") and data.get("hash"):
            user, stored = str(data["user"]), str(data["hash"])
            if len(user) <= 64 and len(stored) <= 512:
                return user, stored
    except (OSError, ValueError, TypeError, UnicodeError):
        pass
    finally:
        if fd is not None:
            os.close(fd)
    return None


def _save_auth_file(username: str, password: str):
    """Grava hash PBKDF2 em arquivo temporário exclusivo e faz substituição atômica."""
    os.makedirs(BASE_DIR, mode=0o700, exist_ok=True)
    payload = {
        "user": username,
        "hash": _hash_password(password),
        "updated": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
    }
    fd, tmp = tempfile.mkstemp(prefix=".panel_auth.", suffix=".tmp", dir=BASE_DIR)
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            fd = -1
            json.dump(payload, f, ensure_ascii=False, indent=2)
            f.write("\n")
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, AUTH_FILE)
        dir_fd = os.open(BASE_DIR, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0))
        try:
            os.fsync(dir_fd)
        finally:
            os.close(dir_fd)
    finally:
        if fd >= 0:
            os.close(fd)
        try:
            os.unlink(tmp)
        except FileNotFoundError:
            pass


def get_panel_user() -> str:
    auth = _load_auth_file()
    if auth:
        return auth[0]
    return _DEFAULT_USER


def get_panel_secret_material():
    """(username, stored_secret) — stored_secret es hash o pass legado."""
    auth = _load_auth_file()
    if auth:
        return auth
    return _DEFAULT_USER, _DEFAULT_PASS

# Sesión (cookie firmada). Si defines PANEL_SECRET las sesiones sobreviven a reinicios.
app.secret_key = os.environ.get("PANEL_SECRET") or secrets.token_hex(32)
app.config.update(
    SESSION_COOKIE_NAME="gp_session",
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_REFRESH_EACH_REQUEST=False,
    SESSION_COOKIE_SAMESITE="Lax",
    SESSION_COOKIE_SECURE=os.environ.get("PANEL_HTTPS") == "1",  # pon PANEL_HTTPS=1 si usas HTTPS
    PERMANENT_SESSION_LIFETIME=timedelta(hours=8),
)
IDLE_SECS = 15 * 60
ABSOLUTE_SECS = 8 * 3600
SHARE_SECS = 60
# Uma instância por serviço. Reiniciar encerra as sessões administrativas.
_sessions = {}
_session_lock = threading.Lock()


def _auth_revision():
    try:
        st = os.stat(AUTH_FILE)
        return (st.st_dev, st.st_ino, st.st_ctime_ns, st.st_size)
    except FileNotFoundError:
        return ("env",) if _DEFAULT_USER and _DEFAULT_PASS else None
    except OSError:
        return None


def _drop_session(sid):
    state = _sessions.pop(sid, None)
    if state and "timer" in state:
        state["timer"].cancel()


def _prune(now, revision):
    for sid, state in list(_sessions.items()):
        if (revision is None or revision != state["revision"]
                or now - state["last"] >= IDLE_SECS
                or now - state["start"] >= ABSOLUTE_SECS):
            _drop_session(sid)
        elif now >= state.get("until", 0):
            state.pop("share", None)


def _start_session(revision):
    session.clear()
    session.permanent = True
    sid = secrets.token_urlsafe(32)
    with _session_lock:
        now = time.monotonic()
        _prune(now, revision)
        if len(_sessions) >= 128:
            _drop_session(next(iter(_sessions)))
        _sessions[sid] = dict(revision=revision, start=now, last=now)
    session.update(auth=True, sid=sid, csrf=secrets.token_hex(32))


def _active(touch=False):
    if not session.get("auth") or not session.get("csrf"):
        return False
    with _session_lock:
        now = time.monotonic()
        _prune(now, _auth_revision())
        state = _sessions.get(session.get("sid"))
        if state is None:
            return False
        if touch:
            state["last"] = now
        return True


def _expire_share(sid, until):
    with _session_lock:
        state = _sessions.get(sid)
        if state and state.get("until") == until:
            state.pop("share", None)


def _queue_share(user, text):
    # Somente na memória do serviço. Nunca incluir a senha no cookie.
    sid = session["sid"]
    with _session_lock:
        state = _sessions.get(sid)
        if not state:
            return
        until = time.monotonic() + SHARE_SECS
        if "timer" in state:
            state["timer"].cancel()
        timer = threading.Timer(SHARE_SECS, _expire_share, args=(sid, until))
        timer.daemon = True
        state.update(share=(user, text), until=until, timer=timer)
        timer.start()


def _take_share():
    with _session_lock:
        _prune(time.monotonic(), _auth_revision())
        state = _sessions.get(session.get("sid"), {})
        if "timer" in state:
            state.pop("timer").cancel()
        return state.pop("share", (None, None))


def csrf_token():
    if "csrf" not in session:
        session["csrf"] = secrets.token_hex(16)
    return session["csrf"]

def csrf_input():
    return f'<input type="hidden" name="csrf" value="{csrf_token()}">'

# Validaciones estrictas de entrada
USER_RE = re.compile(r"^[a-z_][a-z0-9_-]{2,31}$")
NAME_RE = re.compile(r"^[A-Za-z0-9 ._-]{1,40}$")
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
HOST_RE = re.compile(r"^[A-Za-z0-9.\-:]{1,253}$")

# ──────────────────────────────────────────────────────────────
#  UTILIDADES SEGURAS (sin shell: nada de f-strings en comandos)
# ──────────────────────────────────────────────────────────────
def run(args, stdin=None, timeout=15):
    """Ejecuta un comando como lista de argumentos (sin shell)."""
    try:
        r = subprocess.run(args, input=stdin, capture_output=True, text=True, timeout=timeout)
        return r.returncode, ((r.stdout or "") + (r.stderr or "")).strip()
    except Exception as e:
        return 1, str(e)

def audit(msg):
    """Registro de auditoría (nunca guarda contraseñas)."""
    try:
        with open(AUDIT_FILE, "a") as f:
            f.write(f"{datetime.now():%Y-%m-%d %H:%M:%S} {request.remote_addr} {msg}\n")
        os.chmod(AUDIT_FILE, 0o600)
    except Exception:
        pass

# ──────────────────────────────────────────────────────────────
#  SISTEMA DE TOASTS (flash messages sin Flask flash)
# ──────────────────────────────────────────────────────────────
def toast(kind, msg):
    """Encola un toast para mostrarlo en la próxima página."""
    try:
        pending = session.get("toasts", [])
        pending.append({"k": kind, "m": msg})
        session["toasts"] = pending[-5:]  # máximo 5 en cola
    except Exception:
        pass

def render_toasts():
    """Renderiza los toasts pendientes y limpia la cola."""
    pending = session.pop("toasts", []) or []
    if not pending:
        return ""
    icons = {
        "ok": "✅",
        "err": "❌",
        "warn": "⚠️",
        "info": "ℹ️",
    }
    items = []
    for t in pending:
        k = t.get("k", "info")
        m = escape(str(t.get("m", "")))
        ic = icons.get(k, "ℹ️")
        items.append(f'<div class="toast toast-{k}" role="status">{ic} <span>{m}</span></div>')
    return f'<div class="toast-container" id="toastContainer">{"".join(items)}</div>'

# ──────────────────────────────────────────────────────────────
#  AUTENTICACIÓN + ANTI FUERZA BRUTA + CSRF + CABECERAS
# ──────────────────────────────────────────────────────────────
# Confia no IP informado apenas pelo vhost Nginx local com uma credencial
# privada. Outros túneis e acessos locais continuam com o IP da conexão.
@app.before_request
def trusted_nginx_client():
    env = request.environ
    peer = env.get("REMOTE_ADDR")
    identity = env.pop("HTTP_X_VPS_MANAGER_CLIENT_IP", "")
    presented = env.pop("HTTP_X_VPS_MANAGER_PROXY_TOKEN", "")
    if peer != "127.0.0.1" or not re.fullmatch(r"[0-9a-f]{64}", presented) or len(identity) > 45:
        return
    try:
        with open(os.path.join(BASE_DIR, "webpanel", "nginx-proxy.token"), encoding="ascii") as f:
            expected = f.read(66).strip()
        if re.fullmatch(r"[0-9a-f]{64}", expected) and hmac.compare_digest(expected, presented):
            request.remote_addr = str(ipaddress.ip_address(identity))
            env["REMOTE_ADDR"] = request.remote_addr
    except (OSError, ValueError, UnicodeError):
        return


MAX_FAILS = 5
LOCK_SECS = 600
FAILS = {}  # ip -> (intentos, primer_intento)

def check_auth(username, password):
    stored_user, stored_secret = get_panel_secret_material()
    ok_u = hmac.compare_digest(username.encode("utf-8"), stored_user.encode("utf-8"))
    ok_p = _verify_password(password, stored_secret)
    if ok_u and ok_p:
        # Migración automática: si aún era texto plano (env), guardar hash
        if not stored_secret.startswith("pbkdf2_sha256$"):
            try:
                _save_auth_file(stored_user, password)
                audit("AUTH_MIGRATED_TO_HASH")
            except Exception:
                pass
        return True
    return False

def is_locked_out(ip):
    entry = FAILS.get(ip)
    if not entry:
        return False
    count, first = entry
    if time.time() - first > LOCK_SECS:
        FAILS.pop(ip, None)
        return False
    return count >= MAX_FAILS

def register_fail(ip):
    count, first = FAILS.get(ip, (0, time.time()))
    if time.time() - first > LOCK_SECS:
        count, first = 0, time.time()
    FAILS[ip] = (count + 1, first)

def too_many():
    body = ('<div class="empty" style="margin-top:60px"><h2>Demasiados intentos</h2>'
            '<p>Acceso bloqueado temporalmente. Inténtalo de nuevo en unos minutos.</p></div>')
    return Response(page("Bloqueado", body, minimal=True), 429, {"Retry-After": str(LOCK_SECS)})

def requires_auth(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        if not session.get("auth"):
            return redirect(url_for("login"))
        if not _active(touch=True):
            session.clear()
            return redirect(url_for("login", expired=1))
        return f(*args, **kwargs)
    return decorated

def live_panel_data(f):
    """Respostas de atualização não gravam cookies nem renovam a sessão ociosa."""
    @wraps(f)
    def wrapped(*args, **kwargs):
        if not _active():
            return jsonify(error=panel_text("Sessão encerrada. Entre novamente.")), 401
        return f(*args, **kwargs)
    return wrapped


def wants_panel_json():
    return request.accept_mimetypes.best == "application/json"


def csrf_protect(f):
    @wraps(f)
    def wrapper(*args, **kwargs):
        token = request.form.get("csrf", "")
        if not hmac.compare_digest(token.encode(), csrf_token().encode()):
            audit("CSRF_INVALIDO")
            if wants_panel_json():
                return jsonify(kind="err", message=panel_text("Sessão inválida. Reabra o painel e tente novamente.")), 403
            toast("err", "Sesión inválida. Recarga el panel e inténtalo de nuevo.")
            return redirect(url_for("index"))
        return f(*args, **kwargs)
    return wrapper

@app.before_request
def _set_nonce():
    g.nonce = secrets.token_urlsafe(16)

@app.after_request
def _security_headers(resp):
    # Older Werkzeug versions expand relative Location headers using the
    # upstream HTTP scheme. Keep local redirects relative so the browser
    # preserves the public scheme, host and port (including HTTPS via Nginx).
    resp.autocorrect_location_header = False
    n = getattr(g, "nonce", "")
    resp.headers["Content-Security-Policy"] = (
        f"default-src 'none'; script-src 'nonce-{n}'; style-src 'unsafe-inline'; "
        "img-src data:; connect-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'"
    )
    resp.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()"
    resp.headers["X-Frame-Options"] = "DENY"
    resp.headers["X-Content-Type-Options"] = "nosniff"
    resp.headers["Referrer-Policy"] = "no-referrer"
    resp.headers["Cache-Control"] = "no-store"
    return resp

def error_page(msg, code=400, redirect_home=True):
    """Muestra error con toast y opción de volver al panel."""
    toast("err", msg)
    if redirect_home:
        return redirect(url_for("index"))
    body = (
        '<div class="card" style="max-width:520px;margin:30px auto">'
        '<h3 style="color:var(--danger)">No se pudo completar</h3>'
        f'<p>{escape(msg)}</p><a href="/" class="btn btn-ghost">Volver al panel</a></div>'
    )
    return Response(page("Error", body), code)

# ──────────────────────────────────────────────────────────────
#  DISEÑO: ICONOS, CSS, JS, LAYOUT
# ──────────────────────────────────────────────────────────────
def _svg(path, size=20):
    return (f'<svg viewBox="0 0 24 24" width="{size}" height="{size}" fill="none" '
            f'stroke="currentColor" stroke-width="2" stroke-linecap="round" '
            f'stroke-linejoin="round" aria-hidden="true">{path}</svg>')

I_SHIELD  = _svg('<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6l8-3z"/><path d="M9 12l2 2 4-4"/>', 24)
I_PALETTE = _svg('<circle cx="13.5" cy="6.5" r="1"/><circle cx="17.5" cy="10.5" r="1"/><circle cx="8.5" cy="7.5" r="1"/><circle cx="6.5" cy="12.5" r="1"/><path d="M12 3a9 9 0 100 18c1.1 0 1.8-.9 1.8-1.8 0-.5-.2-.9-.5-1.2-.3-.3-.5-.7-.5-1.2 0-1 .8-1.8 1.8-1.8H17a4 4 0 004-4c0-4.4-4-8-9-8z"/>')
I_CHEVRON = _svg('<path d="M6 9l6 6 6-6"/>', 16)
I_ONLINE  = _svg('<path d="M5 12.5a10 10 0 0114 0"/><path d="M8.5 16a5 5 0 017 0"/><circle cx="12" cy="19" r="1"/>', 22)
I_CLOCK   = _svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>', 22)
I_BAN     = _svg('<circle cx="12" cy="12" r="9"/><path d="M5.6 5.6l12.8 12.8"/>', 22)
I_USERS   = _svg('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.5-3.5 3-5.5 6.5-5.5s6 2 6.5 5.5"/><path d="M16 4.5a3.5 3.5 0 010 7"/><path d="M18 14.8c2 .6 3.3 2.3 3.5 5.2"/>', 22)
I_MENU    = _svg('<path d="M4 6h16M4 12h16M4 18h16"/>', 22)
I_LOGOUT  = _svg('<path d="M9 21H5a2 2 0 01-2-2V5a2 2 0 012-2h4"/><path d="M16 17l5-5-5-5"/><path d="M21 12H9"/>', 20)
I_SERVER  = _svg('<rect x="3" y="4" width="18" height="6" rx="1.5"/><rect x="3" y="14" width="18" height="6" rx="1.5"/><path d="M7 7h.01M7 17h.01"/>', 18)
I_BOLT22  = _svg('<path d="M13 2L4 14h7l-1 8 9-12h-7l1-8z"/>', 22)
I_CAL     = _svg('<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>', 22)
I_GRID    = _svg('<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>', 18)
I_TERM    = _svg('<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 9l3 3-3 3"/><path d="M13 15h4"/>', 18)
I_BOLT    = _svg('<path d="M13 2L4 14h7l-1 8 9-12h-7l1-8z"/>', 18)
I_RESELL  = _svg('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.5-3.5 3-5.5 6.5-5.5s6 2 6.5 5.5"/><path d="M16 4.5a3.5 3.5 0 010 7"/><path d="M18 14.8c2 .6 3.3 2.3 3.5 5.2"/>', 18)
I_SEARCH  = _svg('<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>', 18)

# Aplica el tema antes de pintar (evita parpadeo)
THEME_INIT = """<script>(function(){var t='lumex';try{t=localStorage.getItem('gp-theme-v2')||'lumex';}catch(e){}document.documentElement.setAttribute('data-theme',t);})();</script>"""

CSS = """
:root{--radius:14px;--font:'Inter','Segoe UI',system-ui,-apple-system,Roboto,sans-serif;--head-font:var(--font);--mono:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;--on-accent:#fff;}

/* ───── TEMA CLARO ───── */
:root[data-theme="light"]{color-scheme:light;
  --bg:#f3f5f9;--surface:#ffffff;--surface-2:#f7f9fc;--border:#e3e8f0;--text:#0f172a;--muted:#64748b;
  --accent:#2563eb;--ok:#16a34a;--warn:#d97706;--danger:#dc2626;--shadow:0 1px 2px rgba(15,23,42,.05),0 8px 24px rgba(15,23,42,.06);}

/* ───── TEMA OSCURO ───── */
:root[data-theme="dark"]{color-scheme:dark;
  --bg:#0b1220;--surface:#121a2c;--surface-2:#0e1626;--border:#1f2a44;--text:#e6ebf5;--muted:#8a98b3;
  --accent:#4f8cff;--ok:#22c55e;--warn:#f59e0b;--danger:#ef4444;--shadow:0 8px 30px rgba(0,0,0,.35);}

/* ───── TEMA PAPEL ───── */
:root[data-theme="paper"]{color-scheme:light;
  --bg:#efe5d0;--surface:#fbf6ea;--surface-2:#f4ead3;--border:#d8c7a3;--text:#3b2f20;--muted:#7a6a52;
  --accent:#8b4a2b;--ok:#4d7c3a;--warn:#b7791f;--danger:#a63a2f;--radius:6px;
  --font:Georgia,'Palatino Linotype','Book Antiqua',serif;--head-font:Georgia,'Palatino Linotype',serif;
  --shadow:2px 3px 0 rgba(120,90,50,.18);}

/* ───── TEMA GAMING ───── */
:root[data-theme="gaming"]{color-scheme:dark;
  --bg:#07050f;--surface:#110c24;--surface-2:#0b0818;--border:#3a1d6e;--text:#eaf6ff;--muted:#8f86b8;
  --accent:#00f0ff;--accent-2:#ff2bd6;--ok:#39ff88;--warn:#ffb800;--danger:#ff3860;--on-accent:#00161a;--radius:4px;
  --font:'Rajdhani','Segoe UI',system-ui,sans-serif;--head-font:'Orbitron','Rajdhani',system-ui,sans-serif;
  --shadow:0 0 0 1px rgba(0,240,255,.08),0 0 28px rgba(255,43,214,.08);}

*{box-sizing:border-box}
html{scroll-behavior:smooth}
body{margin:0;min-height:100vh;display:flex;flex-direction:column;background:var(--bg);color:var(--text);
  font-family:var(--font);line-height:1.5;transition:background .25s,color .25s;-webkit-font-smoothing:antialiased}
:root[data-theme="paper"] body{background-image:repeating-linear-gradient(0deg,transparent 0 31px,rgba(139,100,50,.08) 31px 32px)}
:root[data-theme="gaming"] body{background-image:radial-gradient(900px 400px at 85% -10%,rgba(255,43,214,.16),transparent 60%),radial-gradient(800px 400px at -10% 0%,rgba(0,240,255,.12),transparent 60%)}
a{color:inherit}

/* ───── TOPBAR ───── */
.topbar{position:sticky;top:0;z-index:50;background:var(--surface);border-bottom:1px solid var(--border);box-shadow:var(--shadow)}
.topbar-in{max-width:1100px;margin:0 auto;padding:12px 16px;display:flex;align-items:center;justify-content:space-between;gap:12px}
.brand{display:flex;align-items:center;gap:10px;text-decoration:none}
.brand-ic{width:40px;height:40px;border-radius:10px;display:grid;place-items:center;background:var(--accent);color:var(--on-accent)}
.brand-t{font-family:var(--head-font);font-weight:700;font-size:17px;letter-spacing:.3px;line-height:1.1}
.brand-s{font-size:12px;color:var(--muted)}
:root[data-theme="gaming"] .brand-t{text-transform:uppercase;letter-spacing:2px;color:var(--accent);text-shadow:0 0 12px rgba(0,240,255,.55)}
:root[data-theme="gaming"] .brand-ic{box-shadow:0 0 18px rgba(0,240,255,.6)}

/* ───── DROPDOWN DE TEMAS ───── */
.dd{position:relative}
.dd-btn{display:flex;align-items:center;gap:8px;padding:8px 12px;border-radius:10px;border:1px solid var(--border);
  background:var(--surface-2);color:var(--text);font:inherit;font-size:14px;font-weight:600;cursor:pointer;transition:.15s}
.dd-btn:hover{border-color:var(--accent);color:var(--accent)}
.dd-btn:focus-visible,.btn:focus-visible,input:focus-visible,.dd-item:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.dd-menu{display:none;position:absolute;right:0;top:calc(100% + 8px);min-width:200px;padding:6px;border-radius:12px;
  background:var(--surface);border:1px solid var(--border);box-shadow:var(--shadow)}
.dd-menu.open{display:block;animation:pop .14s ease-out}
@keyframes pop{from{opacity:0;transform:translateY(-4px)}to{opacity:1;transform:none}}
.dd-title{padding:6px 10px 4px;font-size:11px;font-weight:700;letter-spacing:.8px;text-transform:uppercase;color:var(--muted)}
.dd-item{display:flex;align-items:center;gap:10px;width:100%;padding:9px 10px;border:0;border-radius:8px;background:none;
  color:var(--text);font:inherit;font-size:14px;text-align:left;cursor:pointer}
.dd-item:hover{background:var(--surface-2)}
.dd-item[aria-checked="true"]{background:var(--surface-2);font-weight:700;color:var(--accent)}
.dd-item[aria-checked="true"]::after{content:"✓";margin-left:auto}
.sw{width:18px;height:18px;border-radius:50%;border:1px solid rgba(128,128,128,.4);flex:none}
.sw-light{background:linear-gradient(135deg,#fff 50%,#2563eb 50%)}
.sw-dark{background:linear-gradient(135deg,#121a2c 50%,#4f8cff 50%)}
.sw-paper{background:linear-gradient(135deg,#f4ead3 50%,#8b4a2b 50%)}
.sw-gaming{background:linear-gradient(135deg,#ff2bd6 50%,#00f0ff 50%)}

/* ───── CONTENEDOR ───── */
.container{flex:1;width:100%;max-width:1100px;margin:0 auto;padding:22px 16px 10px}
.section-head{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;margin:30px 0 14px}
.section-title{margin:0;font-family:var(--head-font);font-size:18px;font-weight:700;display:flex;align-items:center;gap:10px}
:root[data-theme="gaming"] .section-title{text-transform:uppercase;letter-spacing:1.5px;color:var(--accent)}
.count{font-size:12px;font-weight:700;padding:2px 9px;border-radius:999px;background:var(--surface-2);border:1px solid var(--border);color:var(--muted)}

/* ───── ESTADÍSTICAS ───── */
.stats{display:grid;grid-template-columns:repeat(4,1fr);gap:12px}
.stat{display:flex;align-items:center;gap:14px;padding:16px;background:var(--surface);border:1px solid var(--border);
  border-radius:var(--radius);box-shadow:var(--shadow)}
.stat-ic{width:44px;height:44px;border-radius:12px;display:grid;place-items:center;flex:none;color:var(--c);
  background:color-mix(in srgb,var(--c) 14%,transparent)}
.stat.ok{--c:var(--ok)}.stat.warn{--c:var(--warn)}.stat.danger{--c:var(--danger)}.stat.accent{--c:var(--accent)}
.stat-num{font-family:var(--head-font);font-size:26px;font-weight:800;line-height:1}
.stat-lbl{font-size:13px;color:var(--muted);margin-top:4px}
:root[data-theme="gaming"] .stat{border-color:color-mix(in srgb,var(--c) 45%,transparent)}
:root[data-theme="gaming"] .stat-num{color:var(--c);text-shadow:0 0 12px var(--c)}

/* ───── FORMULARIOS ───── */
.forms{display:grid;grid-template-columns:1.2fr 1fr;gap:14px;align-items:start}
.card{background:var(--surface);border:1px solid var(--border);border-radius:var(--radius);padding:18px;box-shadow:var(--shadow);transition:border-color .15s,transform .15s}
.card h3{margin:0 0 14px;font-family:var(--head-font);font-size:16px}
.fields{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.fields .full{grid-column:1/-1}
label{display:block;font-size:12px;font-weight:600;color:var(--muted);margin-bottom:5px}
input[type="text"],input[type="password"],input[type="number"]{width:100%;padding:11px 12px;border-radius:10px;
  border:1px solid var(--border);background:var(--surface-2);color:var(--text);font:inherit;font-size:14px;transition:.15s}
input::placeholder{color:var(--muted);opacity:.7}
input:focus{outline:none;border-color:var(--accent);box-shadow:0 0 0 3px color-mix(in srgb,var(--accent) 22%,transparent)}
:root[data-theme="gaming"] input:focus{box-shadow:0 0 12px rgba(0,240,255,.5)}

/* ───── BOTONES ───── */
.btn{display:inline-flex;align-items:center;justify-content:center;gap:6px;padding:10px 14px;border-radius:10px;border:1px solid transparent;
  font:inherit;font-size:13px;font-weight:700;text-decoration:none;cursor:pointer;transition:.15s;white-space:nowrap}
.btn:hover{filter:brightness(1.08);transform:translateY(-1px)}
.btn-block{width:100%;padding:12px;font-size:14px}
.btn-primary{background:var(--accent);color:var(--on-accent)}
.btn-success{background:var(--ok);color:#fff}
:root[data-theme="gaming"] .btn-success{color:#04200f}
.btn-warn{background:color-mix(in srgb,var(--warn) 15%,transparent);color:var(--warn);border-color:color-mix(in srgb,var(--warn) 40%,transparent)}
.btn-danger{background:color-mix(in srgb,var(--danger) 13%,transparent);color:var(--danger);border-color:color-mix(in srgb,var(--danger) 40%,transparent)}
.btn-ghost{background:var(--surface-2);color:var(--text);border-color:var(--border)}
/* Colores fijos de acción (iguales en todos los temas) */
.btn-orange{background:#f97316;color:#fff;border-color:#ea580c}
.btn-yellow{background:#facc15;color:#2b2100;border-color:#eab308}
.btn-red{background:#ef4444;color:#fff;border-color:#dc2626}
:root[data-theme="gaming"] .btn{text-transform:uppercase;letter-spacing:1px;clip-path:polygon(8px 0,100% 0,100% calc(100% - 8px),calc(100% - 8px) 100%,0 100%,0 8px)}
:root[data-theme="gaming"] .btn-primary{box-shadow:0 0 16px rgba(0,240,255,.45)}

/* ───── TARJETAS DE USUARIO ───── */
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:14px}
.card:hover{border-color:var(--accent)}
:root[data-theme="gaming"] .card:hover{box-shadow:0 0 22px rgba(0,240,255,.25)}
.u-head{display:flex;align-items:center;gap:12px;margin-bottom:14px}
.avatar{width:42px;height:42px;border-radius:50%;display:grid;place-items:center;flex:none;font-weight:800;font-size:17px;
  color:var(--on-accent);background:var(--accent)}
.u-name{margin:0;font-size:17px;font-weight:700;word-break:break-all;line-height:1.2}
.u-sub{font-size:12px;color:var(--muted)}
.tag{margin-left:auto;font-size:11px;font-weight:800;letter-spacing:.6px;padding:3px 9px;border-radius:999px;
  color:var(--c);background:color-mix(in srgb,var(--c) 14%,transparent);border:1px solid color-mix(in srgb,var(--c) 35%,transparent)}
.c-ok{--c:var(--ok)}.c-warn{--c:var(--warn)}.c-danger{--c:var(--danger)}.c-muted{--c:var(--muted)}.c-accent{--c:var(--accent)}
.row{display:flex;justify-content:space-between;align-items:center;padding:8px 0;border-top:1px dashed var(--border);font-size:14px}
.row span:first-child{color:var(--muted)}
.dot{display:inline-flex;align-items:center;gap:7px;font-weight:700;color:var(--c)}
.dot::before{content:"";width:8px;height:8px;border-radius:50%;background:var(--c);box-shadow:0 0 0 3px color-mix(in srgb,var(--c) 22%,transparent)}
.actions{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-top:14px}
.actions .btn{padding:9px 6px;font-size:12px}
.credits{font-family:var(--head-font);font-size:22px;font-weight:800;color:var(--accent)}

/* ───── MODALES ───── */
.create-bar{display:flex;gap:10px;flex-wrap:wrap}
.modal{position:fixed;inset:0;z-index:100;display:none;align-items:center;justify-content:center;padding:16px;
  background:rgba(0,0,0,.55);backdrop-filter:blur(3px);-webkit-backdrop-filter:blur(3px)}
.modal.open{display:flex;animation:fade .15s ease-out}
@keyframes fade{from{opacity:0}to{opacity:1}}
.modal-box{width:100%;max-width:460px;max-height:92vh;overflow:auto;padding:20px;background:var(--surface);
  border:1px solid var(--border);border-radius:var(--radius);box-shadow:var(--shadow);animation:pop .18s ease-out}
:root[data-theme="gaming"] .modal-box{border-color:var(--accent);box-shadow:0 0 30px rgba(0,240,255,.25),0 0 60px rgba(255,43,214,.12)}
.modal-head{display:flex;align-items:center;justify-content:space-between;gap:10px;margin-bottom:16px}
.modal-head h3{margin:0;font-family:var(--head-font);font-size:18px}
.modal-x{width:32px;height:32px;border:0;border-radius:8px;background:var(--surface-2);color:var(--muted);font-size:20px;line-height:1;cursor:pointer}
.modal-x:hover{color:var(--text)}
.modal-foot{display:flex;gap:10px;justify-content:flex-end;margin-top:4px}
.modal-foot .btn{flex:1}

/* Confirmação SSH: mesmo cartão e paleta dos outros modais. */
.delete-dialog{margin:auto;padding:0;width:min(calc(100% - 32px),460px);color:var(--text)}
.delete-dialog::backdrop{background:rgba(0,0,0,.62);backdrop-filter:blur(3px)}
.delete-dialog .modal-head{justify-content:flex-start;gap:12px}
.delete-dialog .delete-icon{display:grid;place-items:center;flex:none;width:34px;height:34px;
  border:1px solid var(--danger);border-radius:10px;color:var(--danger);font-weight:800}
.delete-dialog .delete-copy{line-height:1.55;margin:0 0 16px;overflow-wrap:anywhere}
.delete-dialog .modal-foot .btn{min-height:44px}
@media(max-width:360px){.delete-dialog .modal-foot{flex-wrap:wrap}.delete-dialog .modal-foot .btn{flex:1 0 100%}}

/* ───── CONEXIONES ───── */
.meter{height:6px;margin:0 0 6px;border-radius:999px;background:var(--surface-2);border:1px solid var(--border);overflow:hidden}
.meter i{display:block;height:100%;width:var(--w);background:var(--c);border-radius:999px;transition:width .3s}
.conn{font-weight:800;color:var(--c)}

.actions form{margin:0;display:flex}.actions form .btn,.actions>.btn{width:100%}
.actions.two{grid-template-columns:1fr 1fr}
.actions.four{grid-template-columns:repeat(auto-fit,minmax(90px,1fr))}
.mon-row{display:flex;justify-content:space-between;align-items:center;padding:8px 0;font-size:14px}
.mon-row span{color:var(--muted)}
.share-card{margin-bottom:18px;border-color:var(--accent)}
.share-card textarea{color:var(--text);min-height:180px}
.mono{font-family:var(--mono);font-size:13px}

/* ───── MENÚ LATERAL DESPLEGABLE ───── */
[hidden]{display:none!important}
.top-left{display:flex;align-items:center;gap:12px;min-width:0}
.icon-btn{width:40px;height:40px;flex:none;display:grid;place-items:center;border:1px solid var(--border);border-radius:10px;
  background:var(--surface-2);color:var(--text);cursor:pointer;transition:.15s}
.icon-btn:hover{border-color:var(--accent);color:var(--accent)}
.icon-btn:focus-visible,.nav-item:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.drawer-overlay{position:fixed;inset:0;z-index:90;background:rgba(0,0,0,.5);opacity:0;pointer-events:none;transition:opacity .22s}
.drawer-overlay.open{opacity:1;pointer-events:auto}
.drawer{position:fixed;top:0;left:0;bottom:0;z-index:95;width:290px;max-width:85vw;display:flex;flex-direction:column;gap:4px;
  padding:14px;background:var(--surface);border-right:1px solid var(--border);box-shadow:var(--shadow);overflow-y:auto;
  transform:translateX(-105%);visibility:hidden;transition:transform .25s ease,visibility 0s linear .25s}
.drawer.open{transform:none;visibility:visible;transition:transform .25s ease,visibility 0s}
:root[data-theme="gaming"] .drawer{border-right-color:var(--accent);box-shadow:0 0 34px rgba(0,240,255,.28)}
.drawer-head{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:2px 4px 12px;margin-bottom:6px;border-bottom:1px solid var(--border)}
.drawer-brand{display:flex;align-items:center;gap:10px;font-family:var(--head-font);font-weight:700;font-size:16px}
.drawer-brand .brand-ic{width:34px;height:34px}
.side-title{padding:6px 10px;font-size:11px;font-weight:700;letter-spacing:.8px;text-transform:uppercase;color:var(--muted)}
.nav-item{display:flex;align-items:center;gap:12px;width:100%;padding:12px;border:0;border-radius:10px;background:none;
  color:var(--muted);font:inherit;font-size:15px;font-weight:600;text-align:left;cursor:pointer;transition:.15s}
.nav-item:hover{background:var(--surface-2);color:var(--text)}
.nav-item[aria-current="page"]{background:color-mix(in srgb,var(--accent) 14%,transparent);color:var(--accent)}
.nav-item .n{margin-left:auto;min-width:24px;text-align:center;font-size:11px;font-weight:800;padding:2px 8px;border-radius:999px;
  background:var(--surface-2);border:1px solid var(--border);color:var(--muted)}
.nav-item[aria-current="page"] .n{color:var(--accent);border-color:color-mix(in srgb,var(--accent) 40%,transparent)}
:root[data-theme="gaming"] .nav-item[aria-current="page"]{box-shadow:inset 3px 0 0 var(--accent),0 0 16px rgba(0,240,255,.2)}
.drawer-foot{margin-top:auto;padding:12px 6px 2px;border-top:1px solid var(--border);font-size:12px;color:var(--muted)}
.searchbar{margin-top:20px}.searchbar .search{max-width:440px}
.view .section-head:first-child{margin-top:22px}

/* ───── ESTADÍSTICAS POR SECCIÓN ───── */
.stats.three{grid-template-columns:repeat(3,1fr)}
.stats:not([hidden]) ~ .stats:not([hidden]){margin-top:12px}
@media(max-width:860px){.stats.three{grid-template-columns:repeat(2,1fr)}.stats.three .stat:last-child{grid-column:1/-1}}

/* ───── LOGIN / SALIR / SERVICIOS ───── */
.top-right{display:flex;align-items:center;gap:8px}
.logout-form{margin:0}
.icon-btn.danger:hover{border-color:var(--danger);color:var(--danger)}
.svc-grid{grid-template-columns:repeat(auto-fill,minmax(260px,1fr))}
.svc{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:14px 16px}
.svc-name{font-weight:700;font-size:15px}
.login-wrap{min-height:58vh;display:grid;place-items:center;padding:20px 0}
.login-card{width:100%;max-width:400px;padding:28px}
.login-ic{width:48px;height:48px;margin-bottom:14px}
.login-card h2{margin:0;font-family:var(--head-font)}
.muted{color:var(--muted);margin:4px 0 0}
.login-card label{margin-top:16px}
.alert{padding:10px 12px;margin-top:14px;border-radius:10px;font-size:14px;color:var(--c);
  background:color-mix(in srgb,var(--c) 12%,transparent);border:1px solid color-mix(in srgb,var(--c) 35%,transparent)}
.alert-err{--c:var(--danger)}.alert-ok{--c:var(--ok)}
.pw{position:relative}.pw input{padding-right:84px}
.pw-toggle{position:absolute;right:6px;top:50%;transform:translateY(-50%);border:0;background:none;color:var(--accent);
  font:inherit;font-size:12px;font-weight:700;cursor:pointer;padding:6px 8px}
.drawer-foot form{margin:0}

/* ───── BÚSQUEDA ───── */
.search{position:relative;min-width:230px}
.search svg{position:absolute;left:11px;top:50%;transform:translateY(-50%);color:var(--muted)}
.search input{padding-left:36px}

/* ───── VACÍO / RESULTADO ───── */
.empty{padding:26px;text-align:center;color:var(--muted);background:var(--surface);border:1px dashed var(--border);border-radius:var(--radius)}
.empty h2{color:var(--text);margin:0 0 6px}
textarea{width:100%;min-height:120px;padding:12px;border-radius:10px;border:1px solid var(--border);background:var(--surface-2);
  color:var(--accent);font-family:var(--mono);font-size:13px;resize:vertical}
.kv{display:grid;gap:4px;margin:12px 0 16px;font-size:14px}.kv b{color:var(--muted);font-weight:600}
.result-actions{display:flex;gap:10px;margin-top:14px;flex-wrap:wrap}

/* ───── FOOTER ───── */
.footer{margin-top:40px;background:var(--surface);border-top:1px solid var(--border)}
.footer-in{max-width:1100px;margin:0 auto;padding:18px 16px;display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;font-size:13px;color:var(--muted)}
.footer-brand{display:flex;align-items:center;gap:8px;font-weight:700;color:var(--text)}
.footer-brand svg{color:var(--accent)}
.footer-live{display:inline-flex;align-items:center;gap:7px}
.footer-live::before{content:"";width:8px;height:8px;border-radius:50%;background:var(--ok);box-shadow:0 0 0 3px color-mix(in srgb,var(--ok) 25%,transparent)}
:root[data-theme="gaming"] .footer{border-top:1px solid var(--accent-2);box-shadow:0 -6px 24px rgba(255,43,214,.12)}

/* ───── RESPONSIVE ───── */
@media(max-width:860px){.stats{grid-template-columns:repeat(2,1fr)}.forms{grid-template-columns:1fr}}
@media(max-width:520px){.brand-s{display:none}.fields{grid-template-columns:1fr}.grid{grid-template-columns:1fr}
  .dd-label{display:none}.search{width:100%}.footer-in{justify-content:center;text-align:center}}

/* ───── LISTA SSH COMPACTA ───── */
.ssh-card{padding:12px;min-width:0;box-shadow:none}
.ssh-card .u-head{gap:9px;margin-bottom:9px}
.ssh-card .avatar{width:32px;height:32px;font-size:14px}
.ssh-title{min-width:0}
.ssh-card .u-name{font-size:15px;overflow-wrap:anywhere;word-break:normal}
.ssh-card .dot{font-size:10px;gap:5px}
.ssh-card .dot::before{width:6px;height:6px}
.ssh-card .tag{flex-shrink:0;letter-spacing:.1px;font-size:10px;padding:2px 6px}
.ssh-facts{display:grid;grid-template-columns:1fr 1fr;gap:8px;margin:0;padding:7px 0;border-top:1px solid var(--border)}
.ssh-facts dt{color:var(--muted);font-size:11px}
.ssh-facts dd{margin:2px 0 0;font-size:13px;font-weight:700}
.ssh-options{border-top:1px solid var(--border)}
.ssh-options summary{min-height:44px;display:flex;align-items:center;justify-content:space-between;
  list-style:none;cursor:pointer;color:var(--accent);font-weight:700;font-size:13px}
.ssh-options summary::-webkit-details-marker{display:none}
.ssh-options[open] summary span{transform:rotate(180deg)}
.ssh-options .actions{margin-top:0;gap:6px;grid-template-columns:repeat(2,minmax(0,1fr))}
.ssh-options .actions .btn{min-height:44px;white-space:normal}
:root[data-theme="gaming"] .ssh-card:hover{box-shadow:none;border-color:var(--accent)}
@media(max-width:520px){
  .container{padding:12px 12px 10px}.grid{gap:8px}
  .stats[data-stats]{gap:6px}.stats[data-stats] .stat{min-width:0;padding:7px;gap:6px;box-shadow:none}
  .stats[data-stats] .stat-ic{width:25px;height:25px;border-radius:7px}
  .stats[data-stats] .stat-ic svg{width:15px;height:15px}
  .stats[data-stats] .stat-num{font-size:17px}.stats[data-stats] .stat-lbl{font-size:11px;margin-top:2px}
  .stats.three[data-stats]{grid-template-columns:repeat(3,minmax(0,1fr))}
  .stats.three[data-stats] .stat:last-child{grid-column:auto}
  .stats.three[data-stats] .stat-ic{display:none}
  .stats:not([hidden]) ~ .stats:not([hidden]){margin-top:6px}
  .drawer{width:256px;padding:10px}.nav-item{min-height:44px;padding:7px 8px;gap:8px;font-size:13px}
  .drawer-foot{padding-top:8px}.searchbar,.view .section-head:first-child{margin-top:12px}
  .section-title{font-size:15px;gap:6px}.section-head{gap:6px;margin-bottom:8px}
  .create-bar .btn{min-height:44px;padding:6px 9px;font-size:11px}
  :root[data-theme="gaming"] .brand-t{letter-spacing:.6px;text-shadow:none}
}

/* ───── LOGIN MINIMALISTA ───── */
.topbar-minimal .brand-s{opacity:.85}
.topbar-minimal .top-left{min-width:0}
.login-wrap{min-height:calc(100vh - 260px)}

/* ───── TOASTS ───── */
.toast-container{position:fixed;top:78px;right:18px;z-index:200;display:flex;flex-direction:column;gap:10px;
  max-width:min(92vw,380px);pointer-events:none}
.toast{display:flex;align-items:flex-start;gap:10px;padding:12px 14px;border-radius:12px;font-size:14px;font-weight:600;
  background:var(--surface);color:var(--text);border:1px solid var(--border);box-shadow:var(--shadow);
  pointer-events:auto;opacity:0;transform:translateX(20px);animation:toastIn .22s ease-out forwards;line-height:1.35}
.toast span{flex:1;word-break:break-word}
@keyframes toastIn{to{opacity:1;transform:none}}
.toast.out{animation:toastOut .22s ease-in forwards}
@keyframes toastOut{to{opacity:0;transform:translateX(20px)}}
.toast-ok{border-color:color-mix(in srgb,var(--ok) 45%,var(--border));box-shadow:0 8px 24px color-mix(in srgb,var(--ok) 22%,transparent)}
.toast-err{border-color:color-mix(in srgb,var(--danger) 45%,var(--border));box-shadow:0 8px 24px color-mix(in srgb,var(--danger) 22%,transparent)}
.toast-warn{border-color:color-mix(in srgb,var(--warn) 45%,var(--border));box-shadow:0 8px 24px color-mix(in srgb,var(--warn) 22%,transparent)}
.toast-info{border-color:color-mix(in srgb,var(--accent) 45%,var(--border));box-shadow:0 8px 24px color-mix(in srgb,var(--accent) 22%,transparent)}
:root[data-theme="gaming"] .toast-ok{box-shadow:0 0 22px rgba(57,255,136,.45)}
:root[data-theme="gaming"] .toast-err{box-shadow:0 0 22px rgba(255,56,96,.45)}
:root[data-theme="gaming"] .toast-warn{box-shadow:0 0 22px rgba(255,184,0,.45)}
:root[data-theme="gaming"] .toast-info{box-shadow:0 0 22px rgba(0,240,255,.45)}

/* Console VPS-MANAGER: navegação de terminal, controles de navegador. */
:root[data-theme="console"]{color-scheme:dark;--bg:#080d16;--surface:#101929;--surface-2:#0b1422;
  --border:#273a52;--text:#e1edf9;--muted:#a2b6ca;--accent:#60dbea;--ok:#65e6a2;--warn:#ffd079;
  --danger:#ff818e;--on-accent:#071620;--radius:8px;--shadow:none;--head-font:var(--mono)}
.language-form{display:flex;gap:3px;align-items:center;margin:0}
.language-form select,.language-form .btn{min-height:38px;border:1px solid var(--border);border-radius:8px;background:var(--surface-2);color:var(--text);font:inherit}
.language-form select{max-width:110px;padding:0 4px;font-size:12px}
.language-form .btn{padding:0 7px}
@media(max-width:510px){.topbar-in{flex-wrap:wrap;gap:6px}.top-right{flex-wrap:wrap}.language-form select{max-width:96px}}
.sw-console{background:linear-gradient(135deg,#101929 50%,#60dbea 50%)}
.console-hero[hidden]{display:none}
.console-hero{display:grid;gap:12px;padding:16px;margin-bottom:14px;border:1px solid var(--border);
  border-radius:var(--radius);background:var(--surface)}
.console-bar,.console-metric-head,.console-links{display:flex;align-items:center;justify-content:space-between;gap:8px}
.console-bar h1{margin:0;font:750 clamp(18px,4vw,26px)/1.1 var(--head-font)}
.console-kicker{font:700 11px var(--mono);letter-spacing:.12em;color:var(--accent);margin:0 0 5px}
.console-time{font:600 11px var(--mono);color:var(--muted);text-align:right}
.console-metrics{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.console-metric{min-width:0;border:1px solid var(--border);border-radius:6px;background:var(--surface-2);padding:8px 10px}
.console-metric-head{font:700 12px var(--mono);color:var(--muted);margin-bottom:6px;flex-wrap:wrap}
.console-metric-head output{color:var(--text);font-variant-numeric:tabular-nums}
.console-metric progress{width:100%;height:5px;display:block;accent-color:var(--accent)}
.console-links{justify-content:flex-start;flex-wrap:wrap}
.console-links .btn{width:auto;min-height:44px}
#userGrid{grid-template-columns:minmax(0,1fr);gap:6px}
#userGrid .ssh-card{display:grid;align-items:center;grid-template-columns:minmax(0,1.3fr) minmax(0,1fr) minmax(96px,.43fr);
  gap:10px;padding:8px 12px;box-shadow:none}
#userGrid .ssh-card .u-head{margin:0;gap:8px;min-width:0}
#userGrid .ssh-card .avatar{width:30px;height:30px;flex:none;font-size:13px}
#userGrid .ssh-card .u-name{font-size:14px;overflow-wrap:anywhere}
#userGrid .ssh-card .tag{font-size:10px;padding:3px 5px;max-width:8em;text-align:center}
#userGrid .ssh-facts{padding:0;border:0;margin:0;gap:8px}
#userGrid .ssh-facts dt{font-size:10px}
#userGrid .ssh-facts dd{font-size:12px;margin:0}
#userGrid .ssh-options{margin:0;border:0;min-width:0}
#userGrid .ssh-options > summary{padding:0 4px;gap:5px;min-height:44px;font-size:12px}
#userGrid .ssh-card:has(details[open]) .ssh-options{grid-column:1/-1;border-top:1px solid var(--border)}
#userGrid .ssh-options .actions{margin:0;gap:6px}
.console-controls{display:flex;flex-wrap:wrap;gap:6px;margin-bottom:10px}
.console-controls .btn{min-height:44px}
.console-note{font-size:13px;color:var(--muted);margin:8px 0 12px}
.svc-grid .svc{padding:10px;box-shadow:none}
@media(max-width:640px){
  #userGrid .ssh-card{grid-template-columns:minmax(0,1fr) 82px;gap:3px 8px;padding:8px 9px}
  #userGrid .ssh-card .u-head{grid-column:1/-1}
  .console-metric{padding:7px 6px}.console-hero{padding:10px}.console-time{max-width:105px}
}
@media(prefers-reduced-motion:reduce){html{scroll-behavior:auto}}

/* LumeX Web SSH: tema principal exclusivo do painel Web SSH. */
:root[data-theme="lumex"]{color-scheme:dark;--bg:#07111d;--surface:#0d1b2b;--surface-2:#0a1624;
  --border:#183b50;--text:#eaf7ff;--muted:#8da8bb;--accent:#08c9f4;--accent-2:#facc15;
  --ok:#21d18b;--warn:#f5b942;--danger:#ff536b;--on-accent:#03131c;--radius:16px;
  --shadow:0 12px 34px rgba(0,0,0,.24),0 0 0 1px rgba(8,201,244,.035)}
:root[data-theme="lumex"] body{background-image:radial-gradient(900px 460px at 85% -12%,rgba(8,201,244,.13),transparent 62%),radial-gradient(700px 380px at -12% 18%,rgba(250,204,21,.055),transparent 64%)}
:root[data-theme="lumex"] .topbar{background:rgba(7,17,29,.94);backdrop-filter:blur(18px);border-bottom-color:#15506a}
:root[data-theme="lumex"] .brand-ic{background:linear-gradient(135deg,#08c9f4,#0876b9);box-shadow:0 0 22px rgba(8,201,244,.25)}
:root[data-theme="lumex"] .brand-t{color:#f4fbff;letter-spacing:.8px}
:root[data-theme="lumex"] .brand-t::after{content:" LUMEX";color:#facc15}
:root[data-theme="lumex"] .section-title{color:#eaf7ff;letter-spacing:.2px}
:root[data-theme="lumex"] .stat,:root[data-theme="lumex"] .card{border-color:#19445b;background:linear-gradient(145deg,rgba(14,31,48,.98),rgba(9,22,36,.98))}
:root[data-theme="lumex"] .stat:hover,:root[data-theme="lumex"] .card:hover{border-color:#08c9f4;box-shadow:0 12px 34px rgba(0,0,0,.28),0 0 20px rgba(8,201,244,.09)}
:root[data-theme="lumex"] .stat-ic{border-radius:14px}
:root[data-theme="lumex"] .stat-num{color:var(--c);text-shadow:0 0 16px color-mix(in srgb,var(--c) 20%,transparent)}
:root[data-theme="lumex"] .btn-primary{background:linear-gradient(135deg,#08c9f4,#0876b9);box-shadow:0 6px 18px rgba(8,201,244,.18)}
:root[data-theme="lumex"] .nav-item[aria-current="page"]{background:linear-gradient(90deg,rgba(8,201,244,.18),rgba(8,201,244,.045));box-shadow:inset 3px 0 #08c9f4}
:root[data-theme="lumex"] .drawer{background:linear-gradient(180deg,#0d1b2b,#081421);border-right-color:#15506a}
:root[data-theme="lumex"] .tag{backdrop-filter:blur(8px)}
:root[data-theme="lumex"] .meter{height:8px;border:0;background:#142b3c}
:root[data-theme="lumex"] .footer{background:#081522;border-top-color:#15506a}
:root[data-theme="lumex"] .sw-lumex{background:linear-gradient(135deg,#08c9f4 0 48%,#facc15 49% 72%,#e52d43 73%)}
:root[data-theme="lumex"] input:focus,:root[data-theme="lumex"] textarea:focus{box-shadow:0 0 0 3px rgba(8,201,244,.15)}
:root[data-theme="lumex"] .dd-menu{backdrop-filter:blur(18px)}
@media(max-width:520px){:root[data-theme="lumex"] .brand-t{letter-spacing:.2px}}

/* Dashboard LumeX Web SSH — composição desktop e mobile */
:root[data-theme="lumex"] body{min-height:100vh}
:root[data-theme="lumex"] .topbar{position:sticky;top:0;z-index:80;min-height:72px}
:root[data-theme="lumex"] .container{max-width:1540px;padding:30px clamp(18px,3vw,46px) 28px}
:root[data-theme="lumex"] .console-hero{position:relative;overflow:hidden;padding:30px 32px;border:1px solid #17445b;border-radius:22px;background:linear-gradient(115deg,rgba(12,34,52,.98),rgba(8,23,38,.96) 62%,rgba(8,53,70,.8));box-shadow:0 20px 55px rgba(0,0,0,.22);margin:8px 0 22px}
:root[data-theme="lumex"] .console-hero:after{content:"";position:absolute;width:330px;height:330px;right:-95px;top:-175px;border:1px solid rgba(8,201,244,.16);border-radius:50%;box-shadow:0 0 0 34px rgba(8,201,244,.025),0 0 0 72px rgba(8,201,244,.02);pointer-events:none}
:root[data-theme="lumex"] .console-bar{position:relative;z-index:1;align-items:flex-start;margin-bottom:24px}
:root[data-theme="lumex"] .console-kicker{color:#08c9f4;font-size:11px;font-weight:800;letter-spacing:2px}
:root[data-theme="lumex"] .console-bar h1{font-size:clamp(25px,3vw,34px);letter-spacing:-1px;margin:5px 0}
:root[data-theme="lumex"] .console-time{border:1px solid #20536a;background:rgba(7,17,29,.5);padding:9px 13px;border-radius:999px;color:#a9c4d3;font-size:12px}
:root[data-theme="lumex"] .console-metrics{position:relative;z-index:1;display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}
:root[data-theme="lumex"] .console-metric{padding:15px 17px;border:1px solid rgba(65,132,157,.25);border-radius:15px;background:rgba(4,17,29,.48)}
:root[data-theme="lumex"] .console-metric-head{font-size:12px;color:#9bb8c8;font-weight:700;letter-spacing:.7px}
:root[data-theme="lumex"] .console-metric output{float:right;color:#f3fbff;font-size:17px;font-weight:800}
:root[data-theme="lumex"] .console-metric progress{width:100%;height:7px;margin-top:13px;border:0;border-radius:20px;overflow:hidden;accent-color:#08c9f4}
:root[data-theme="lumex"] .console-links{position:relative;z-index:1;display:flex;gap:9px;flex-wrap:wrap;margin-top:18px}
:root[data-theme="lumex"] .stats{gap:15px;margin:0 0 24px}
:root[data-theme="lumex"] .stat{min-height:108px;padding:20px;border-radius:18px;box-shadow:0 10px 28px rgba(0,0,0,.12)}
:root[data-theme="lumex"] .stat-num{font-size:30px;font-weight:800;letter-spacing:-1px}
:root[data-theme="lumex"] .stat-lbl{font-size:12px;letter-spacing:.35px;color:#9bb5c5}
:root[data-theme="lumex"] .searchbar{max-width:760px;margin:24px 0}
:root[data-theme="lumex"] .card{border-radius:17px;box-shadow:0 10px 30px rgba(0,0,0,.12)}
:root[data-theme="lumex"] .section-head{margin-top:34px}
:root[data-theme="lumex"] .btn{border-radius:11px;font-weight:700;transition:transform .18s ease,box-shadow .18s ease,border-color .18s ease}
:root[data-theme="lumex"] .btn:hover{transform:translateY(-1px)}
:root[data-theme="lumex"] .drawer{box-shadow:24px 0 60px rgba(0,0,0,.35)}
@media(min-width:900px){:root[data-theme="lumex"] .drawer{width:290px;max-width:82vw}}
@media(max-width:760px){
 :root[data-theme="lumex"] .container{padding:16px 13px 22px}
 :root[data-theme="lumex"] .console-hero{padding:21px 17px;border-radius:18px}
 :root[data-theme="lumex"] .console-metrics{grid-template-columns:1fr;gap:9px}
 :root[data-theme="lumex"] .console-metric{padding:12px 14px}
 :root[data-theme="lumex"] .stats{grid-template-columns:repeat(2,minmax(0,1fr));gap:9px}
 :root[data-theme="lumex"] .stat{min-height:88px;padding:13px;border-radius:14px}
 :root[data-theme="lumex"] .stat-num{font-size:24px}
 :root[data-theme="lumex"] .console-bar{gap:12px;flex-direction:column}
 :root[data-theme="lumex"] .console-time{align-self:flex-start}
}
@media(prefers-reduced-motion:no-preference){:root[data-theme="lumex"] .stat,:root[data-theme="lumex"] .card{transition:border-color .2s ease,box-shadow .2s ease,transform .2s ease}}

"""

_JS_LABELS = ('Claro', 'Oscuro', 'Papel', 'Tema', 'Mostrar', 'Ocultar', 'Copiado!', 'Não copiou', 'Buscando IP…', 'IP indisponível', 'Sessão encerrada.', 'Não foi possível carregar os serviços. Toque em Atualizar.', 'Status indisponível', 'Excluindo…', 'Não consegui confirmar a exclusão. Confira a conta antes de tentar novamente.', 'Excluir conta', 'Ativo há {0}')

JS = """
(function(){
  function tr(key){return WEB_TEXT[key]||key;}
  var root=document.documentElement,
      btn=document.getElementById('themeBtn'),
      menu=document.getElementById('themeMenu'),
      label=document.getElementById('themeLabel'),
      names={console:'Console',light:tr('Claro'),dark:tr('Oscuro'),paper:tr('Papel'),gaming:'Gaming',lumex:'LumeX Web SSH'};
  function mark(t){
    menu.querySelectorAll('[data-t]').forEach(function(b){b.setAttribute('aria-checked', b.dataset.t===t);});
    if(label) label.textContent=names[t]||tr('Tema');
  }
  function closeMenu(){menu.classList.remove('open');btn.setAttribute('aria-expanded','false');}
  function setTheme(t){
    root.setAttribute('data-theme',t);
    try{localStorage.setItem('gp-theme-v2',t);}catch(e){}
    mark(t);
  }
  mark(root.getAttribute('data-theme'));
  btn.addEventListener('click',function(e){
    e.stopPropagation();
    var open=menu.classList.toggle('open');
    btn.setAttribute('aria-expanded',open);
  });
  menu.addEventListener('click',function(e){
    var b=e.target.closest('[data-t]');
    if(b){setTheme(b.dataset.t);closeMenu();}
  });
  document.addEventListener('click',function(e){if(!menu.contains(e.target))closeMenu();});
  document.addEventListener('keydown',function(e){if(e.key==='Escape'){closeMenu();closeModals();setDrawer(false);}});

  function openModal(id){
    var m=document.getElementById(id); if(!m) return;
    m.classList.add('open'); document.body.style.overflow='hidden';
    var i=m.querySelector('input'); if(i) setTimeout(function(){i.focus();},50);
  }
  function closeModals(){
    document.querySelectorAll('.modal.open').forEach(function(m){m.classList.remove('open');});
    document.body.style.overflow='';
  }
  document.querySelectorAll('[data-open]').forEach(function(b){
    b.addEventListener('click',function(){closeMenu();openModal(b.dataset.open);});
  });
  document.querySelectorAll('[data-close]').forEach(function(b){b.addEventListener('click',closeModals);});
  document.querySelectorAll('.modal').forEach(function(m){
    m.addEventListener('mousedown',function(e){if(e.target===m)closeModals();});
  });

  var q=document.getElementById('search');
  function applySearch(){
    if(!q) return;
    var v=q.value.trim().toLowerCase();
    document.querySelectorAll('[data-name]').forEach(function(c){
      c.style.display=c.dataset.name.indexOf(v)>-1?'':'none';
    });
  }
  if(q) q.addEventListener('input',applySearch);

  var menuBtn=document.getElementById('menuBtn'),
      drawer=document.getElementById('drawer'),
      drawerOv=document.getElementById('drawerOv');
  function setDrawer(open){
    if(!drawer||!menuBtn) return;
    var was=drawer.classList.contains('open');
    drawer.classList.toggle('open',open);
    drawerOv.classList.toggle('open',open);
    drawer.setAttribute('aria-hidden',open?'false':'true');
    menuBtn.setAttribute('aria-expanded',open?'true':'false');
    document.body.style.overflow=open?'hidden':'';
    if(open){var a=drawer.querySelector('[aria-current]')||drawer.querySelector('.nav-item');if(a)a.focus();}
    else if(was){menuBtn.focus();}
  }
  if(menuBtn){
    menuBtn.addEventListener('click',function(){closeMenu();setDrawer(!drawer.classList.contains('open'));});
    drawerOv.addEventListener('click',function(){setDrawer(false);});
    document.getElementById('drawerClose').addEventListener('click',function(){setDrawer(false);});
  }

  var navBtns=document.querySelectorAll('[data-nav]'), views=document.querySelectorAll('.view');
  function showView(v){
    if(!Array.from(navBtns).some(function(b){return b.dataset.nav===v;})) v='all';
    views.forEach(function(s){
      if(v==='all') s.hidden = !['overview','ssh'].includes(s.dataset.view);
      else s.hidden = (s.dataset.view !== v);
    });
    navBtns.forEach(function(b){
      if(b.dataset.nav===v) b.setAttribute('aria-current','page'); else b.removeAttribute('aria-current');
    });
    document.querySelectorAll('[data-stats]').forEach(function(s){s.hidden=!(s.dataset.stats===v||(v==='all'&&s.dataset.stats==='ssh'));});
    var sw=document.getElementById('searchWrap'); if(sw) sw.style.display=(['resellers','services','monitor','bot'].includes(v))?'none':'';
    try{localStorage.setItem('gp-view',v);}catch(e){}
    if(window.history&&history.replaceState) history.replaceState(null,'','#'+v);
    if(v==='monitor'||v==='all') startStats(); else stopStats();
    if(v==='services') refreshServices();
    if(v==='bot') refreshBot();
  }
  if(navBtns.length){
    navBtns.forEach(function(b){b.addEventListener('click',function(){showView(b.dataset.nav);setDrawer(false);window.scrollTo(0,0);});});
    var start=(location.hash||'').replace('#','');
    if(!start){try{start=localStorage.getItem('gp-view')||'all';}catch(e){start='all';}}
  }
  var sshClientHost='';
  document.addEventListener('click',function(e){
    var b=e.target.closest('[data-copy]'); if(!b || b.disabled) return;
    var txt=b.dataset.copy, old=b.textContent;
    function feedback(label){b.textContent=label;setTimeout(function(){b.textContent=old;},1600);}
    function fallback(value){
      var t=document.createElement('textarea');t.value=value;document.body.appendChild(t);t.select();
      var copied=false;
      try{copied=document.execCommand('copy');}catch(err){}
      t.remove();feedback(copied?tr('Copiado!'):tr('Não copiou'));
    }
    function copy(value){
      if(navigator.clipboard&&window.isSecureContext){
        navigator.clipboard.writeText(value).then(function(){feedback(tr('Copiado!'));})
          .catch(function(){fallback(value);});
      }else{fallback(value);}
    }
    if(!b.hasAttribute('data-ssh-lookup')){copy(txt);return;}
    if(sshClientHost){copy(txt.replace('IP_OU_DOMINIO_DA_VPS',sshClientHost));return;}
    b.disabled=true;b.textContent=tr('Buscando IP…');
    fetchPanel('/api/ssh-host',{cache:'no-store'}).then(function(data){
      sshClientHost=data.host||'';
      copy(sshClientHost?txt.replace('IP_OU_DOMINIO_DA_VPS',sshClientHost):txt);
    }).catch(function(){feedback(tr('IP indisponível'));}).finally(function(){b.disabled=false;});
  });
  document.querySelectorAll('[data-reload]').forEach(function(b){b.addEventListener('click',function(){location.reload();});});
  document.querySelectorAll('[data-toggle-pw]').forEach(function(b){
    b.addEventListener('click',function(){
      var i=b.parentNode.querySelector('input'), show=i.type==='password';
      i.type=show?'text':'password'; b.textContent=show?tr('Ocultar'):tr('Mostrar');
    });
  });
  document.querySelectorAll('form[data-confirm]').forEach(function(f){
    f.addEventListener('submit',function(e){if(!confirm(f.dataset.confirm))e.preventDefault();});
  });

  // As consultas periódicas não reabrem a sessão nem interrompem uma edição.
  var sshGrid=document.getElementById('userGrid'),
      deleteDialog=document.getElementById('modalDeleteSsh'),
      sshVersion=0, sshLoading=false, deleteBusy=false, sessionBusy=false, previousSshHtml=null;
  function fetchPanel(url, options){
    return fetch(url,options).then(function(r){
      if(r.status===401 || r.redirected){
        window.location.replace('/login?expired=1');
        throw new Error(tr('Sessão encerrada.'));
      }
      return r.json();
    });
  }
  function sshCanRefresh(force){
    return sshGrid && !sessionBusy && !deleteBusy && !document.hidden &&
      !sshGrid.closest('.view').hidden &&
      (force || (!document.querySelector('.modal.open,dialog[open]') &&
                 !sshGrid.contains(document.activeElement) &&
                 !sshGrid.querySelector('details[open]')));
  }
  function refreshSSH(force){
    if(sshLoading || !sshCanRefresh(force)) return;
    sshLoading=true;
    var version=sshVersion;
    return fetchPanel('/api/ssh',{cache:'no-store'}).then(function(data){
      if(version!==sshVersion || !sshCanRefresh(force)) return;
      if(data.html!==previousSshHtml){
        sshGrid.innerHTML=data.html;
        previousSshHtml=data.html;
        applySearch();
      }
      document.querySelectorAll('[data-ssh-count]').forEach(function(el){
        el.textContent=data.counts[el.dataset.sshCount];
      });
    }).catch(function(){}).finally(function(){
      sshLoading=false;
      if(version!==sshVersion) refreshSSH(true);
    });
  }
  function refreshServices(){
    var grid=document.getElementById('serviceGrid');
    if(!grid || sessionBusy || grid.dataset.loading==='1') return;
    grid.dataset.loading='1';
    fetchPanel('/api/services',{cache:'no-store'}).then(function(data){
      if(!sessionBusy) grid.innerHTML=data.html;
    }).catch(function(){
      grid.textContent=tr('Não foi possível carregar os serviços. Toque em Atualizar.');
    }).finally(function(){grid.dataset.loading='0';});
  }
  function refreshBot(){
    var el=document.getElementById('officialBotStatus');
    if(!el || sessionBusy || el.dataset.loading==='1') return;
    el.dataset.loading='1';
    fetchPanel('/api/official-bot',{cache:'no-store'}).then(function(data){
      if(sessionBusy) return;
      el.textContent=data.status;
      el.className='dot '+(data.active?'c-ok':'c-muted');
    }).catch(function(){el.textContent=tr('Status indisponível');})
      .finally(function(){el.dataset.loading='0';});
  }
  var botBtn=document.getElementById('refreshOfficialBot');
  if(botBtn) botBtn.addEventListener('click',refreshBot);
  var serviceButton=document.getElementById('refreshServices');
  if(serviceButton) serviceButton.addEventListener('click',refreshServices);
  if(sshGrid){
    setInterval(function(){refreshSSH(false);},12000);
    document.addEventListener('visibilitychange',function(){if(!document.hidden) refreshSSH(false);});
  }

  document.querySelectorAll('[data-session-form]').forEach(function(form){
    form.addEventListener('submit',function(e){
      if(sessionBusy){e.preventDefault();return;}
      sessionBusy=true;
      stopStats();
      var label=form.dataset.sessionForm;
      document.querySelectorAll('[data-session-form] button[type=submit]').forEach(function(b){
        b.disabled=true;
        if(b.form===form){
          b.setAttribute('aria-label',label);
          if(!b.classList.contains('icon-btn')) b.textContent=label;
        }
      });
      var status=document.createElement('div');
      status.className='toast-container';
      var msg=document.createElement('div');
      msg.className='toast toast-info';msg.setAttribute('role','status');msg.textContent=label;
      status.appendChild(msg);document.body.appendChild(status);
    });
  });
  window.addEventListener('pageshow',function(e){if(e.persisted) location.reload();});

  function showSSHNotice(message,kind){
    var spot=document.getElementById('liveSshNotice');
    var msg=document.createElement('div');
    msg.className='toast toast-'+(kind==='warn'?'warn':'ok');
    msg.setAttribute('role','status');msg.textContent=message;
    spot.replaceChildren(msg);setTimeout(function(){msg.remove();},5000);
  }

  if(deleteDialog){
    var deleteForm=document.getElementById('formDeleteSsh'),
        deleteSubmit=document.getElementById('confirmDeleteSsh'),
        deleteCancel=document.getElementById('cancelDeleteSsh'),
        deleteError=document.getElementById('deleteSshError'), deleteTrigger;
    sshGrid.addEventListener('click',function(e){
      var b=e.target.closest('[data-delete-ssh]');if(!b || sessionBusy) return;
      var u=b.dataset.deleteSsh;
      deleteTrigger=b;
      deleteForm.setAttribute('action','/action/delete/'+encodeURIComponent(u));
      document.getElementById('deleteSshUser').textContent=u;
      deleteError.hidden=true;
      deleteSubmit.disabled=false;
      deleteDialog.showModal();
    });
    deleteCancel.addEventListener('click',function(){if(!deleteBusy) deleteDialog.close();});
    deleteDialog.addEventListener('cancel',function(e){if(deleteBusy) e.preventDefault();});
    deleteForm.addEventListener('submit',function(e){
      if(!deleteDialog.open || deleteBusy || deleteSubmit.disabled){e.preventDefault();return;}
      if(!window.fetch) return;
      e.preventDefault();
      var card=deleteTrigger.closest('.ssh-card'), formData=new FormData(deleteForm);
      sshVersion+=1;deleteBusy=true;
      deleteSubmit.disabled=true;deleteSubmit.textContent=tr('Excluindo…');
      deleteCancel.disabled=true;deleteError.hidden=true;
      fetchPanel(deleteForm.action,{method:'POST',body:formData,headers:{'Accept':'application/json'}})
        .then(function(data){
          if(data.kind==='err'){deleteError.textContent=data.message;deleteError.hidden=false;return;}
          if(data.kind!=='ok' && data.kind!=='warn') throw new Error();
          card.remove();
          deleteDialog.close();
          if(q && q.offsetParent) q.focus({preventScroll:true});
          showSSHNotice(data.message,data.kind);
        }).catch(function(){
          deleteError.textContent=tr('Não consegui confirmar a exclusão. Confira a conta antes de tentar novamente.');
          deleteError.hidden=false;
        }).finally(function(){
          deleteBusy=false;deleteSubmit.disabled=!deleteDialog.open;deleteCancel.disabled=false;
          deleteSubmit.textContent=tr('Excluir conta');
          if(!deleteDialog.open) refreshSSH(true);
        });
    });
    deleteDialog.addEventListener('close',function(){
      deleteSubmit.disabled=true;
      deleteForm.removeAttribute('action');
      if(deleteTrigger && deleteTrigger.isConnected) deleteTrigger.focus();
    });
  }

  if(sshGrid) sshGrid.addEventListener('click',function(e){
    var b=e.target.closest('[data-open-edit]');if(!b || sessionBusy) return;
    var u=b.dataset.user, form=document.getElementById('formEdit');
    if(!form) return;
    form.action='/edit_ssh/'+encodeURIComponent(u);
    document.getElementById('editUserLabel').value=u;
    document.getElementById('eDays').value=b.dataset.days||'30';
    document.getElementById('eLimit').value=b.dataset.limit||'1';
    document.getElementById('ePass').value='';
    openModal('modalEdit');
  });

  // ── TOASTS: auto-cierre ──
  var tc=document.getElementById('toastContainer');
  if(tc){
    tc.querySelectorAll('.toast').forEach(function(t){
      setTimeout(function(){
        t.classList.add('out');
        t.addEventListener('animationend',function(){t.remove();});
      },4200);
    });
  }

  // ── Monitor VPS (poll + gráfica simple de red) ──
  var statsTimer=null, netHist=[], lastNet=null;
  function hb(n){
    n=Number(n)||0; var u=['B','KB','MB','GB','TB'];
    for(var i=0;i<u.length;i++){ if(n<1024||i===u.length-1) return (i?n.toFixed(1):Math.round(n))+' '+u[i]; n/=1024; }
  }
  function barColor(pct){
    if(pct>=90) return 'var(--danger)';
    if(pct>=70) return 'var(--warn)';
    return 'var(--ok)';
  }
  function paintNetChart(){
    var c=document.getElementById('netChart'); if(!c||!netHist.length) return;
    var ctx=c.getContext('2d'), w=c.width, h=c.height, max=1;
    netHist.forEach(function(p){ if(p.rx>max)max=p.rx; if(p.tx>max)max=p.tx; });
    ctx.clearRect(0,0,w,h);
    function line(key,color){
      ctx.beginPath(); ctx.strokeStyle=color; ctx.lineWidth=2;
      netHist.forEach(function(p,i){
        var x=i/(Math.max(netHist.length-1,1))*(w-8)+4;
        var y=h-4-(p[key]/max)*(h-12);
        if(i===0) ctx.moveTo(x,y); else ctx.lineTo(x,y);
      });
      ctx.stroke();
    }
    line('rx','#22c55e'); line('tx','#4f8cff');
  }
  function applyStats(s){
    var set=function(id,v){ var el=document.getElementById(id); if(el) el.textContent=v; };
    [['Cpu',s.cpu],['Ram',s.ram_pct],['Disk',s.disk_pct]].forEach(function(entry){
      set('overview'+entry[0],entry[1]+'%');
      var bar=document.getElementById('overviewBar'+entry[0]);
      if(bar) bar.value=entry[1];
    });
    set('overviewUptime',tr('Ativo há {0}').replace('{0}',s.uptime_human));
    set('mCpu', s.cpu+'%'); set('mCpu2', s.cpu+'%');
    set('mRam', s.ram_pct+'%'); set('mRam2', s.ram_pct+'%');
    set('mRamTxt', hb(s.ram_used)+' / '+hb(s.ram_total));
    set('mDisk', s.disk_pct+'%'); set('mDisk2', s.disk_pct+'%');
    set('mDiskTxt', hb(s.disk_used)+' / '+hb(s.disk_total));
    set('mUp', s.uptime_human);
    set('mLoad', s.load1.toFixed(2)+' · '+s.load5.toFixed(2)+' · '+s.load15.toFixed(2));
    set('mRx', hb(s.net_rx)); set('mTx', hb(s.net_tx)); set('mNet', hb(s.net_rx+s.net_tx));
    [['bCpu',s.cpu],['bRam',s.ram_pct],['bDisk',s.disk_pct]].forEach(function(x){
      var el=document.getElementById(x[0]); if(!el) return;
      el.style.setProperty('--w', x[1]+'%');
      el.style.background=barColor(x[1]);
    });
    var rateRx=0, rateTx=0;
    if(lastNet && s.ts>lastNet.ts){
      var dt=Math.max(1, s.ts-lastNet.ts);
      rateRx=Math.max(0,(s.net_rx-lastNet.rx)/dt);
      rateTx=Math.max(0,(s.net_tx-lastNet.tx)/dt);
    }
    lastNet={rx:s.net_rx, tx:s.net_tx, ts:s.ts};
    netHist.push({rx:rateRx, tx:rateTx});
    if(netHist.length>40) netHist.shift();
    paintNetChart();
  }
  function fetchStats(){
    if(!sessionBusy && !document.hidden) fetchPanel('/api/stats',{cache:'no-store'}).then(applyStats).catch(function(){});
  }
  function startStats(){
    if(statsTimer) return;
    fetchStats();
    statsTimer=setInterval(fetchStats, 5000);
  }
  function stopStats(){ if(statsTimer){ clearInterval(statsTimer); statsTimer=null; } }
  var btnR=document.getElementById('statsRefresh');
  if(btnR) btnR.addEventListener('click', fetchStats);
  if(navBtns.length) showView(start);

})();

"""

TOPBAR = f"""
<header class="topbar"><div class="topbar-in">
  <div class="top-left">%%MENU%%<a class="brand" href="/">
    <span class="brand-ic">{I_SHIELD}</span>
    <span><div class="brand-t" translate="no">PAINELWEB SSH</div><div class="brand-s">Administración VPS</div></span>
  </a></div>
  <div class="top-right">%%LOGOUT%%%%LANGUAGE%%
  <div class="dd">
    <button class="dd-btn" id="themeBtn" aria-haspopup="true" aria-expanded="false" aria-label="Cambiar tema" title="Cambiar tema">
      {I_PALETTE}<span class="dd-label" id="themeLabel">Tema</span>{I_CHEVRON}
    </button>
    <div class="dd-menu" id="themeMenu" role="menu">
      <div class="dd-title">Apariencia</div>
      <button class="dd-item" role="menuitemradio" data-t="console"><span class="sw sw-console"></span>Console</button>
      <button class="dd-item" role="menuitemradio" data-t="light"><span class="sw sw-light"></span>Claro</button>
      <button class="dd-item" role="menuitemradio" data-t="dark"><span class="sw sw-dark"></span>Oscuro</button>
      <button class="dd-item" role="menuitemradio" data-t="paper"><span class="sw sw-paper"></span>Papel</button>
      <button class="dd-item" role="menuitemradio" data-t="gaming"><span class="sw sw-gaming"></span>Gaming</button>
      <button class="dd-item" role="menuitemradio" data-t="lumex"><span class="sw sw-lumex"></span>LumeX Web SSH</button>
    </div>
  </div>
  </div>
</div></header>
"""

FOOTER = f"""
<footer class="footer"><div class="footer-in">
  <div class="footer-brand">{_svg('<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6l8-3z"/>', 18)} VPS MANAGER</div>
  <div class="footer-live">v2.3</div>
  <div>© %%YEAR%% Todos os direitos reservados</div>
</div></footer>
"""

def language_picker():
    current = panel_locale()
    options = "".join(f'<option value="{lang}" lang="{lang}" translate="no"'
                      f'{" selected" if lang == current else ""}>{label}</option>'
                      for lang, label in WEB_LANGUAGES.items())
    return (f'<form class="language-form" action="/language" method="POST">{csrf_input()}'
            f'<select name="lang" aria-label="Idioma" title="Idioma">{options}</select>'
            '<button type="submit" class="btn btn-ghost" title="Aplicar idioma" aria-label="Aplicar idioma">✓</button></form>')


def page(title, body, nav="", minimal=False):
    n = getattr(g, "nonce", "")
    logout_btn = (f'<form method="POST" action="/logout" class="logout-form" data-session-form="Encerrando sessão…">{csrf_input()}'
                  f'<button type="submit" class="icon-btn danger" aria-label="Cerrar sesión" title="Cerrar sesión">{I_LOGOUT}</button></form>'
                  ) if session.get("auth") else ""
    menu_btn = (f'<button type="button" class="icon-btn" id="menuBtn" aria-label="Abrir menú" '
                f'aria-controls="drawer" aria-expanded="false">{I_MENU}</button>') if nav else ""
    init = THEME_INIT.replace("<script>", f'<script nonce="{n}">')

    if minimal:
        topbar = f"""
<header class="topbar topbar-minimal"><div class="topbar-in">
  <a class="brand" href="/">
    <span class="brand-ic">{I_SHIELD}</span>
    <span><div class="brand-t" translate="no">PAINELWEB SSH</div><div class="brand-s">Administración VPS</div></span>
  </a>
  <div class="top-right">
    %%LANGUAGE%%
    <div class="dd">
      <button class="dd-btn" id="themeBtn" aria-haspopup="true" aria-expanded="false" aria-label="Cambiar tema" title="Cambiar tema">
        {I_PALETTE}<span class="dd-label" id="themeLabel">Tema</span>{I_CHEVRON}
      </button>
      <div class="dd-menu" id="themeMenu" role="menu">
        <div class="dd-title">Apariencia</div>
        <button class="dd-item" role="menuitemradio" data-t="console"><span class="sw sw-console"></span>Console</button>
      <button class="dd-item" role="menuitemradio" data-t="light"><span class="sw sw-light"></span>Claro</button>
        <button class="dd-item" role="menuitemradio" data-t="dark"><span class="sw sw-dark"></span>Oscuro</button>
        <button class="dd-item" role="menuitemradio" data-t="paper"><span class="sw sw-paper"></span>Papel</button>
        <button class="dd-item" role="menuitemradio" data-t="gaming"><span class="sw sw-gaming"></span>Gaming</button>
      <button class="dd-item" role="menuitemradio" data-t="lumex"><span class="sw sw-lumex"></span>LumeX Web SSH</button>
      </div>
    </div>
  </div>
</div></header>
"""
    else:
        topbar = TOPBAR.replace("%%MENU%%", menu_btn).replace("%%LOGOUT%%", logout_btn)

    topbar = topbar.replace("%%LANGUAGE%%", language_picker())
    translations = {k: panel_text(k) for k in _JS_LABELS}
    js_text = json.dumps(translations, ensure_ascii=True).replace("<", r"\u003c")
    return (
        f"<!DOCTYPE html><html lang='{panel_locale()}'><head><meta charset='utf-8'>"
        "<meta name='google' content='notranslate'>"
        "<meta name='viewport' content='width=device-width, initial-scale=1'>"
        "<meta name='robots' content='noindex,nofollow'>"
        f"<title>{escape(panel_text(title))} · PAINELWEB SSH</title>"
        + init +
        f"<style>{CSS}</style></head><body>"
        + topbar + nav + render_toasts() +
        f"<main class='container'>{body}</main>"
        + FOOTER.replace("%%YEAR%%", str(datetime.now().year)) +
        f'<script nonce="{n}">const WEB_TEXT={js_text};{JS}</script></body></html>'
    )

# ──────────────────────────────────────────────────────────────
#  HELPERS DEL SISTEMA
# ──────────────────────────────────────────────────────────────
def trusted_ssh_marker(path):
    """Aceita somente arquivos de cadastro reais, controlados pelo root."""
    try:
        info = os.stat(path, follow_symlinks=False)
    except OSError:
        return False
    return stat.S_ISREG(info.st_mode) and info.st_uid == 0 and not (info.st_mode & 0o022)


def managed_users():
    """A lista e as rotas de edição usam o mesmo cadastro do VPS-MANAGER."""
    protected_names = {"root", "nobody", "opc", "ubuntu", "debian", "ec2-user",
                       "admin", "fedora", "centos", "rocky", "almalinux", "snap_daemon"}
    admin_groups = {"root", "sudo", "wheel", "adm", "admin", "docker", "lxd",
                    "incus-admin", "disk", "shadow", "libvirt"}
    groups = [g for g in grp.getgrall() if g.gr_name in admin_groups]
    protected_gids = {0} | {g.gr_gid for g in groups}
    protected_members = {u for group in groups for u in group.gr_mem}
    users = []
    try:
        # Somente contas locais; não inclui logins de LDAP ou outros provedores NSS.
        with open("/etc/passwd", encoding="utf-8", errors="replace") as f:
            for line in f:
                p = line.rstrip("\n").split(":")
                if len(p) != 7 or not p[2].isdecimal() or not p[3].isdecimal():
                    continue
                name, uid, gid, shell = p[0], int(p[2]), int(p[3]), p[6]
                if (not USER_RE.fullmatch(name) or not 1000 <= uid < 65534
                        or name in protected_names or name.startswith("snapd-")
                        or gid in protected_gids or name in protected_members):
                    continue
                limit_path = os.path.join(BASE_DIR, f"limite_{name}")
                banner_path = os.path.join(BASE_DIR, f"banner_{name}.net")
                if trusted_ssh_marker(limit_path) or (
                    shell in {"/bin/false", "/usr/bin/false"} and trusted_ssh_marker(banner_path)
                ):
                    users.append(name)
    except OSError:
        return []
    return users


def shadow_info():
    """usuario -> (hash, días_de_expiración_desde_1970)."""
    info = {}
    try:
        with open("/etc/shadow") as f:
            for line in f:
                p = line.rstrip("\n").split(":")
                if len(p) >= 8:
                    info[p[0]] = (p[1], p[7])
    except Exception:
        pass
    return info

def connections_by_user():
    """Conexiones SSH activas por usuario (una sola lectura de procesos)."""
    counts = {}
    _, out = run(["ps", "-eo", "user:32=,args="])
    for line in out.splitlines():
        parts = line.strip().split(None, 1)
        if len(parts) == 2 and parts[1].startswith("sshd:") and parts[0] != "root":
            counts[parts[0]] = counts.get(parts[0], 0) + 1
    return counts

def read_limit(u):
    try:
        with open(os.path.join(BASE_DIR, f"limite_{u}")) as f:
            return int(f.read().strip() or 0)
    except Exception:
        return 0

def strip_match(text, u):
    """Quita el bloque 'Match User <u>' exacto (no afecta a usuarios con nombre parecido)."""
    lines = text.split("\n")
    out, i = [], 0
    while i < len(lines):
        if lines[i].strip() == f"Match User {u}":
            i += 1
            if i < len(lines) and lines[i].strip().startswith("Banner "):
                i += 1
            continue
        out.append(lines[i])
        i += 1
    return "\n".join(out)

def edit_sshd_config(modify, *, reload_only=False):
    """Modifica sshd_config, valida con 'sshd -t' y restaura si queda inválido."""
    try:
        with open(SSHD_CONFIG) as f:
            original = f.read()
    except Exception as e:
        return False, f"No se pudo leer sshd_config: {e}"
    try:
        updated = modify(original)
    except Exception as e:
        return False, f"Não foi possível preparar a configuração SSH: {e}"
    if reload_only and updated == original:
        return True, ""
    sshd_bin = shutil.which("sshd") or ("/usr/sbin/sshd" if os.path.exists("/usr/sbin/sshd") else None)
    if reload_only and not sshd_bin:
        return False, "Não foi possível localizar o sshd para validar a configuração."
    try:
        with open(SSHD_CONFIG, "w") as f:
            f.write(updated)
        if sshd_bin:
            code, _ = run([sshd_bin, "-t"])
            if code != 0:
                with open(SSHD_CONFIG, "w") as f:
                    f.write(original)
                return False, "La configuración SSH quedó inválida; se restauró la anterior."
        if run(["systemctl", "reload", "ssh"])[0] != 0:
            if reload_only:
                with open(SSHD_CONFIG, "w") as f:
                    f.write(original)
                return False, "Não foi possível recarregar o SSH; a configuração anterior foi restaurada."
            run(["systemctl", "restart", "ssh"])
        return True, ""
    except Exception as e:
        try:
            with open(SSHD_CONFIG, "w") as f:
                f.write(original)
        except Exception:
            pass
        return False, f"Error editando sshd_config: {e}"

def write_banner(u, exp_date, days, limit):
    path = os.path.join(BASE_DIR, f"banner_{u}.net")
    try:
        with open("/etc/issue.net") as f:
            base = f.read()
    except Exception:
        base = ""
    extra = (
        "<br><font color='cyan'>=======================</font><br>"
        f"<font color='yellow'>👤 Usuario:</font> <font color='white'>{u}</font><br>"
        f"<font color='yellow'>📅 Expira:</font> <font color='white'>{exp_date} ({days} Días)</font><br>"
        f"<font color='yellow'>🔒 Límite:</font> <font color='white'>{limit} Conexiones</font><br>"
        "<font color='cyan'>=======================</font><br>\n"
    )
    with open(path, "w") as f:
        f.write(base + extra)
    return path

# ── Cuentas V2Ray guardadas por el panel ─────────────────────
def load_v2():
    try:
        with open(V2_FILE) as f:
            data = json.load(f)
        return data if isinstance(data, list) else []
    except Exception:
        return []

def save_v2(items):
    tmp = V2_FILE + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(items, f, ensure_ascii=False, indent=2)
    os.replace(tmp, V2_FILE)

# ── Integración real con Xray ────────────────────────────────
class XrayError(Exception):
    pass

_v2_tl = threading.RLock()
_v2_depth = 0
_v2_fd = None

@contextmanager
def v2_lock():
    """Bloqueo reentrante (hilos + procesos) para serializar JSON y config.json."""
    global _v2_depth, _v2_fd
    with _v2_tl:
        if _v2_depth == 0:
            os.makedirs(BASE_DIR, exist_ok=True)
            _v2_fd = open(V2_LOCK_FILE, "a")
            fcntl.flock(_v2_fd, fcntl.LOCK_EX)
        _v2_depth += 1
        try:
            yield
        finally:
            _v2_depth -= 1
            if _v2_depth == 0:
                try:
                    fcntl.flock(_v2_fd, fcntl.LOCK_UN)
                finally:
                    _v2_fd.close()
                    _v2_fd = None

def _journal_tail():
    rc, out = run(["journalctl", "-u", XRAY_SERVICE, "-n", "6", "--no-pager", "-o", "cat"], timeout=10)
    return out.strip()[-500:] if rc == 0 else ""

def _xray_restart_ok():
    """Reinicia Xray. Devuelve (ok, detalle); si falla, el detalle trae las últimas líneas del log."""
    run(["systemctl", "reset-failed", XRAY_SERVICE], timeout=10)      # evita 'start-limit-hit' por reinicios seguidos
    rc, out = run(["systemctl", "restart", XRAY_SERVICE], timeout=30)
    if rc != 0:
        return False, (out + " " + _journal_tail()).strip()
    time.sleep(1.0)
    rc, out = run(["systemctl", "is-active", XRAY_SERVICE], timeout=10)
    if rc == 0 and out.strip() == "active":
        return True, ""
    return False, (out.strip() + " | " + _journal_tail()).strip(" |")

def _xray_mutate(mutator):
    try:
        return _xray_mutate_inner(mutator)
    except OSError as e:
        raise XrayError(f"Error de archivo/permisos ({e}). ¿El panel corre como root?")

def _xray_mutate_inner(mutator):
    """
    Lee config.json, aplica mutator(cfg) -> bool (¿cambió?), valida con
    `xray run -test`, escribe de forma atómica, reinicia el servicio y, si algo
    falla, restaura el respaldo. Devuelve True si hubo cambios.
    """
    with v2_lock():
        try:
            with open(XRAY_CONFIG, encoding="utf-8") as f:
                original = f.read()
            cfg = json.loads(original)
        except FileNotFoundError:
            raise XrayError("No existe la config de Xray. Instala el motor desde el menú VMess/VLESS.")
        except ValueError as e:
            raise XrayError(f"config.json de Xray no es JSON válido: {e}")

        if not mutator(cfg):
            return False

        new_text = json.dumps(cfg, indent=2, ensure_ascii=False) + "\n"
        original_stat = os.stat(XRAY_CONFIG)
        mode = original_stat.st_mode & 0o777

        # 1) Validar una copia con extensión .json en /tmp (Xray exige .json y, si usa
        #    -confdir, no debe haber .json extra en su carpeta).
        import tempfile
        chk_fd, chk = tempfile.mkstemp(prefix="xray_check_", suffix=".json")
        try:
            with os.fdopen(chk_fd, "w", encoding="utf-8") as f:
                f.write(new_text)
            rc, out = run([XRAY_BIN, "run", "-test", "-config", chk], timeout=20)
        finally:
            try: os.remove(chk)
            except OSError: pass
        if rc != 0:
            raise XrayError(f"Xray rechazó la configuración: {out[-300:]}")

        # 2) Escritura atómica del archivo real (temporal en la misma carpeta, sin .json)
        tmp = XRAY_CONFIG + ".panel.tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
        os.fchmod(fd, 0o644)        # el umask del proceso no debe dejar la config ilegible para el usuario de Xray
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(new_text)

        backup = XRAY_CONFIG + ".panel.bak"
        try:
            with open(backup, "w", encoding="utf-8") as f:
                f.write(original)
            os.chmod(backup, 0o600)
        except OSError:
            pass
        os.chown(tmp, -1, original_stat.st_gid)
        os.replace(tmp, XRAY_CONFIG)

        ok, out = _xray_restart_ok()
        if not ok:
            with open(XRAY_CONFIG, "w", encoding="utf-8") as f:
                f.write(original)
            os.chmod(XRAY_CONFIG, 0o644)
            ok2, _ = _xray_restart_ok()
            if ok2:
                raise XrayError(f"Xray no arrancó con el cambio (se restauró la config anterior): {out[-400:]}")
            raise XrayError("Xray tampoco arranca con la config anterior: el problema es del servidor "
                            f"(puerto 80/443 ocupado, certificado ilegible o servicio dañado), no de la cuenta. Detalle: {out[-400:]}")
        return True

def _xray_targets(cfg, proto):
    """Inbounds donde van los clientes: todos los VMess; los VLESS con transporte WS (no los de fallback)."""
    out = []
    for ib in cfg.get("inbounds", []):
        if not isinstance(ib, dict) or ib.get("protocol") != proto:
            continue
        if proto == "vless" and (ib.get("streamSettings") or {}).get("network") != "ws":
            continue
        out.append(ib)
    return out

def xray_add_client(proto, v_uuid, email):
    """Registra el UUID como cliente de Xray (se busca el inbound por protocolo, no por índice)."""
    def m(cfg):
        ibs = _xray_targets(cfg, proto)
        if not ibs:
            raise XrayError(f"No hay inbound {proto.upper()} (WS) en config.json. Usa 'Reinstalar / Reparar Motor Xray' en el menú.")
        changed = False
        for ib in ibs:
            clients = ib.setdefault("settings", {}).setdefault("clients", [])
            if not any(isinstance(c, dict) and c.get("id") == v_uuid for c in clients):
                c = {"id": v_uuid, "email": email}
                if proto == "vmess":
                    c = {"id": v_uuid, "alterId": 0, "email": email}
                clients.append(c)
                changed = True
        return changed
    return _xray_mutate(m)

def xray_remove_clients(uuids):
    """Quita uno o varios UUID de cualquier inbound (VMess o VLESS). Idempotente; un solo reinicio."""
    ids = set(uuids)
    def m(cfg):
        changed = False
        for ib in cfg.get("inbounds", []):
            if not isinstance(ib, dict):
                continue
            st = ib.get("settings")
            clients = st.get("clients") if isinstance(st, dict) else None
            if not isinstance(clients, list):
                continue
            keep = [c for c in clients if not (isinstance(c, dict) and c.get("id") in ids)]
            if len(keep) != len(clients):
                st["clients"] = keep
                changed = True
        return changed
    return _xray_mutate(m)

def v2_proto(it):
    return "vless" if str(it.get("protocol", "")).lower() == "vless" else "vmess"

def vless_link(alias, dom, v_uuid, tls):
    q = (f"path=%2Fvless&security=tls&encryption=none&type=ws&host={dom}&sni={dom}" if tls
         else "path=%2Fvless&security=none&encryption=none&type=ws")
    return f"vless://{v_uuid}@{dom}:{443 if tls else 80}?{q}#{quote(alias)}"

def vmess_link(alias, dom, v_uuid, tls):
    data = {"v": "2", "ps": alias, "add": dom, "port": "443" if tls else "80", "id": v_uuid, "aid": "0",
            "scy": "auto", "net": "ws", "type": "none", "host": dom, "path": "/vmess",
            "tls": "tls" if tls else "none"}
    if tls:
        data["sni"] = dom
        data["alpn"] = ""
    raw = json.dumps(data, separators=(",", ":"), ensure_ascii=False)
    return "vmess://" + base64.b64encode(raw.encode("utf-8")).decode("utf-8")

def v2_days_left(it):
    """Días restantes (None si la cuenta no tiene vencimiento registrado)."""
    exp = str(it.get("expires", ""))
    try:
        return (datetime.strptime(exp, "%Y-%m-%d").date() - date.today()).days
    except ValueError:
        return None

def purge_expired_v2():
    """Quita de Xray las cuentas vencidas y las marca como inactivas. Devuelve cuántas."""
    with v2_lock():
        items = load_v2()
        today = date.today().isoformat()
        expired = [it for it in items if isinstance(it, dict) and it.get("active", True) and not it.get("blocked")
                   and UUID_RE.match(str(it.get("uuid", ""))) and it.get("expires") and str(it["expires"]) < today]
        if not expired:
            return 0
        xray_remove_clients([it["uuid"] for it in expired])   # si falla, no se marca nada
        for it in expired:
            it["active"] = False
        save_v2(items)
        return len(expired)

_v2_worker_started = False
def _v2_expiry_worker():
    while True:
        try:
            n = purge_expired_v2()
            if n:
                try:
                    with open(AUDIT_FILE, "a") as f:
                        f.write(f"{datetime.now():%Y-%m-%d %H:%M:%S} - EXPIRE_V2RAY {n} cuenta(s) retirada(s) de Xray\n")
                except Exception:
                    pass
        except Exception:
            pass
        time.sleep(V2_EXPIRY_CHECK_SECS)

def start_v2_worker():
    global _v2_worker_started
    if not _v2_worker_started:
        _v2_worker_started = True
        threading.Thread(target=_v2_expiry_worker, daemon=True, name="v2-expiry").start()

@app.before_request
def _lazy_start_worker():
    start_v2_worker()

# ── Generador de códigos QR (sin dependencias; modo byte, corrección L, versiones 1-40) ──
_QR_ECC = (-1, 7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30)
_QR_BLK = (-1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25)

def _qr_mul(x, y):
    z = 0
    for i in range(7, -1, -1):
        z = (z << 1) ^ ((z >> 7) * 0x11D)
        z ^= ((y >> i) & 1) * x
    return z

def _qr_divisor(deg):
    res = [0] * (deg - 1) + [1]
    root = 1
    for _ in range(deg):
        for j in range(deg):
            res[j] = _qr_mul(res[j], root)
            if j + 1 < deg:
                res[j] ^= res[j + 1]
        root = _qr_mul(root, 2)
    return res

def _qr_rem(data, div):
    res = [0] * len(div)
    for b in data:
        f = b ^ res.pop(0)
        res.append(0)
        for i, c in enumerate(div):
            res[i] ^= _qr_mul(c, f)
    return res

def _qr_raw(ver):
    r = (16 * ver + 128) * ver + 64
    if ver >= 2:
        na = ver // 7 + 2
        r -= (25 * na - 10) * na - 55
        if ver >= 7:
            r -= 36
    return r

def _qr_matrix(text):
    """Devuelve la matriz de módulos (lista de listas de bool) para `text`."""
    raw = text.encode("utf-8")
    for ver in range(1, 41):
        cap = _qr_raw(ver) // 8 - _QR_ECC[ver] * _QR_BLK[ver]
        ccbits = 8 if ver < 10 else 16
        if 4 + ccbits + 8 * len(raw) <= cap * 8:
            break
    else:
        raise ValueError("Texto demasiado largo para un QR")
    bits = [0, 1, 0, 0] + [(len(raw) >> i) & 1 for i in range(ccbits - 1, -1, -1)]
    for b in raw:
        bits += [(b >> i) & 1 for i in range(7, -1, -1)]
    bits += [0] * min(4, cap * 8 - len(bits))
    bits += [0] * (-len(bits) % 8)
    data = [int("".join(map(str, bits[i:i + 8])), 2) for i in range(0, len(bits), 8)]
    pad = 0xEC
    while len(data) < cap:
        data.append(pad)
        pad ^= 0xEC ^ 0x11
    nb, el, rawcw = _QR_BLK[ver], _QR_ECC[ver], _qr_raw(ver) // 8
    nshort, slen = nb - rawcw % nb, rawcw // nb
    div, blocks, k = _qr_divisor(el), [], 0
    for i in range(nb):
        dat = data[k:k + slen - el + (0 if i < nshort else 1)]
        k += len(dat)
        ecc = _qr_rem(dat, div)
        if i < nshort:
            dat = dat + [0]
        blocks.append(dat + ecc)
    cw = []
    for i in range(len(blocks[0])):
        for j, blk in enumerate(blocks):
            if i != slen - el or j >= nshort:
                cw.append(blk[i])

    size = ver * 4 + 17
    mod = [[False] * size for _ in range(size)]
    fn = [[False] * size for _ in range(size)]
    def setf(x, y, d):
        mod[y][x] = bool(d); fn[y][x] = True
    for i in range(size):
        setf(6, i, i % 2 == 0); setf(i, 6, i % 2 == 0)
    for cx, cy in ((3, 3), (size - 4, 3), (3, size - 4)):
        for dy in range(-4, 5):
            for dx in range(-4, 5):
                x, y = cx + dx, cy + dy
                if 0 <= x < size and 0 <= y < size:
                    setf(x, y, max(abs(dx), abs(dy)) not in (2, 4))
    if ver > 1:
        na = ver // 7 + 2
        step = (ver * 8 + na * 3 + 5) // (na * 4 - 4) * 2
        pos = list(reversed([(ver * 4 + 10) - i * step for i in range(na - 1)] + [6]))
        for i in range(na):
            for j in range(na):
                if (i == 0 and j == 0) or (i == 0 and j == na - 1) or (i == na - 1 and j == 0):
                    continue
                for dy in range(-2, 3):
                    for dx in range(-2, 3):
                        setf(pos[i] + dx, pos[j] + dy, max(abs(dx), abs(dy)) != 1)
    def fmt(mask):
        d = (1 << 3) | mask          # nivel de corrección L = 01
        r = d
        for _ in range(10):
            r = (r << 1) ^ ((r >> 9) * 0x537)
        b = ((d << 10) | r) ^ 0x5412
        bit = lambda i: (b >> i) & 1
        for i in range(6): setf(8, i, bit(i))
        setf(8, 7, bit(6)); setf(8, 8, bit(7)); setf(7, 8, bit(8))
        for i in range(9, 15): setf(14 - i, 8, bit(i))
        for i in range(8): setf(size - 1 - i, 8, bit(i))
        for i in range(8, 15): setf(8, size - 15 + i, bit(i))
        setf(8, size - 8, True)
    fmt(0)
    if ver >= 7:
        r = ver
        for _ in range(12):
            r = (r << 1) ^ ((r >> 11) * 0x1F25)
        b = (ver << 12) | r
        for i in range(18):
            a, c = size - 11 + i % 3, i // 3
            setf(a, c, (b >> i) & 1); setf(c, a, (b >> i) & 1)
    i = 0
    for right in range(size - 1, 0, -2):
        if right <= 6:
            right -= 1
        for vert in range(size):
            for j in range(2):
                x = right - j
                y = size - 1 - vert if ((right + 1) & 2) == 0 else vert
                if not fn[y][x] and i < len(cw) * 8:
                    mod[y][x] = bool((cw[i >> 3] >> (7 - (i & 7))) & 1)
                    i += 1
    masks = (lambda x, y: (x + y) % 2 == 0, lambda x, y: y % 2 == 0, lambda x, y: x % 3 == 0,
             lambda x, y: (x + y) % 3 == 0, lambda x, y: (x // 3 + y // 2) % 2 == 0,
             lambda x, y: x * y % 2 + x * y % 3 == 0, lambda x, y: (x * y % 2 + x * y % 3) % 2 == 0,
             lambda x, y: ((x + y) % 2 + x * y % 3) % 2 == 0)
    def apply(m):
        f = masks[m]
        for y in range(size):
            for x in range(size):
                if not fn[y][x] and f(x, y):
                    mod[y][x] = not mod[y][x]
    _PA = (1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0)
    _PB = (0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1)
    def penalty():
        p = 0
        for g in (mod, [list(c) for c in zip(*mod)]):
            for row in g:
                run = 1
                for k2 in range(1, size + 1):
                    if k2 < size and row[k2] == row[k2 - 1]:
                        run += 1
                    else:
                        if run >= 5:
                            p += 3 + run - 5
                        run = 1
                bits_ = [1 if v else 0 for v in row]
                for k2 in range(size - 10):
                    w = tuple(bits_[k2:k2 + 11])
                    if w == _PA or w == _PB:
                        p += 40
        for y in range(size - 1):
            for x in range(size - 1):
                if mod[y][x] == mod[y][x + 1] == mod[y + 1][x] == mod[y + 1][x + 1]:
                    p += 3
        dark = sum(map(sum, mod))
        tot = size * size
        p += ((abs(dark * 20 - tot * 10) + tot - 1) // tot - 1) * 10
        return p
    best, bestp = 0, None
    for m in range(8):
        apply(m); fmt(m)
        pe = penalty()
        if bestp is None or pe < bestp:
            best, bestp = m, pe
        apply(m)
    apply(best); fmt(best)
    return mod

def _qr_svg(text, border=4):
    m = _qr_matrix(text)
    n = len(m)
    d = []
    for y, row in enumerate(m):
        x = 0
        while x < n:
            if row[x]:
                s = x
                while x < n and row[x]:
                    x += 1
                d.append(f"M{s + border},{y + border}h{x - s}v1h-{x - s}z")
            else:
                x += 1
    t = n + 2 * border
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {t} {t}" style="width:100%;max-width:320px;height:auto;display:block;margin:0 auto" '
            f'shape-rendering="crispEdges"><rect width="{t}" height="{t}" fill="#fff"/><path d="{"".join(d)}" fill="#000"/></svg>')

def qr_svg(text):
    """QR como SVG inline (la CSP solo permite img data:, así que se incrusta en la página). Sin dependencias."""
    try:
        return _qr_svg(text)
    except Exception:
        return None

def get_domain(lookup=True):
    try:
        with open(os.path.join(BASE_DIR, "dominio")) as f:
            d = f.read().strip()
        if d and HOST_RE.match(d):
            return d
    except Exception:
        pass
    if not lookup:
        return ""
    _, value = run(["curl", "-4fsS", "--max-time", "3", "https://ipv4.icanhazip.com"], timeout=4)
    try:
        return str(ipaddress.IPv4Address(value.strip()))
    except ValueError:
        return ""

def _read_port(filename, default):
    """Lee un puerto configurado por el menú (/etc/vps-manager/<archivo>)."""
    try:
        with open(os.path.join(BASE_DIR, filename)) as f:
            v = f.read().strip()
        return int(v) if v.isdigit() else default
    except Exception:
        return default

def services_list():
    """Misma lista que menu_puertos() del menu.sh (incluye los puertos dinámicos)."""
    items = [
        (22, "SSH (OpenSSH)"), (80, "HTTP / Xray WS"), (443, "Xray SSL/VLESS"), (53, "DNS (SlowDNS)"),
        (1194, "OpenVPN TCP"), (2081, "OpenVPN Web"), (2083, "Trojan TLS"),
        (_read_port("bhttp_port", 8080), "BHTTP Custom"),
        (_read_port("hcr_port", 8880), "HCR Proxy PRO"),
        (_read_port("ssl_port", 444), "SSL / TLS Proxy"),
        (8181, "Web Panel UI"),
        (7100, "BadVPN (Game 7100)"), (7200, "BadVPN (Game 7200)"), (7300, "BadVPN (Game 7300)"),
        (25000, "UDP Custom"), (5432, "CheckUser API"), (8888, "Online App"),
    ]
    try:
        with open("/etc/autostart") as f:
            txt = f.read()
        m_std = re.search(r"(?<!4g)check\.py (\d+)", txt)
        m_4g = re.search(r"4gcheck\.py (\d+)", txt)
        if m_std:
            items.append((int(m_std.group(1)), "CheckUser Estándar"))
        if m_4g:
            items.append((int(m_4g.group(1)), "CheckUser Conecta4G"))
    except Exception:
        pass
    return items



def services_status():
    """Estado de puertos y servicios, igual que el Monitor de Puertos del menu.sh."""
    listening = set()
    udp = set()
    _, out = run(["ss", "-lntuH"], timeout=2)
    for line in out.splitlines():
        cols = line.split()
        if len(cols) >= 5:
            port = cols[4].rsplit(":", 1)[-1]
            if port.isdigit():
                listening.add(int(port))
                if cols[0].startswith("udp"):
                    udp.add(int(port))
    items = [{"port": str(p), "name": n, "active": p in listening} for p, n in services_list()]

    zivpn = run(["systemctl", "is-active", "--quiet", "zivpn.service"], timeout=2)[0] == 0 or 5667 in udp
    _, udp_procs = run(["ss", "-lnup"], timeout=2)
    hysteria = run(["systemctl", "is-active", "--quiet", "hysteria.service"], timeout=2)[0] == 0 or "hysteria" in udp_procs
    items.append({"port": "6000-19999", "name": "Zivpn UDP", "active": zivpn})
    items.append({"port": "Hysteria v1", "name": "Hysteria QUIC", "active": hysteria})
    return items

def post_btn(action_url, label, cls, confirm=None):
    c = f' data-confirm="{escape(confirm)}"' if confirm else ""
    return (f'<form method="POST" action="{escape(action_url)}"{c}>{csrf_input()}'
            f'<button type="submit" class="btn {cls}">{label}</button></form>')


# ──────────────────────────────────────────────────────────────
#  MONITOR DEL SISTEMA (CPU, RAM, disco, uptime, red)
# ──────────────────────────────────────────────────────────────
def _read_cpu_times():
    try:
        with open("/proc/stat") as f:
            parts = f.readline().split()
        nums = [int(x) for x in parts[1:9]]
        idle = nums[3] + (nums[4] if len(nums) > 4 else 0)
        total = sum(nums)
        return idle, total
    except Exception:
        return 0, 0


def system_stats(sample_cpu=True):
    """Métricas actuales del VPS para el dashboard."""
    stats = {
        "cpu": 0.0,
        "ram_used": 0, "ram_total": 0, "ram_pct": 0.0,
        "disk_used": 0, "disk_total": 0, "disk_pct": 0.0,
        "uptime_secs": 0, "uptime_human": "—",
        "net_rx": 0, "net_tx": 0,
        "load1": 0.0, "load5": 0.0, "load15": 0.0,
        "ts": int(time.time()),
    }
    try:
        if sample_cpu:
            idle1, total1 = _read_cpu_times()
            time.sleep(0.12)
            idle2, total2 = _read_cpu_times()
            dt = total2 - total1
            di = idle2 - idle1
            if dt > 0:
                stats["cpu"] = round(max(0.0, min(100.0, 100.0 * (1.0 - di / dt))), 1)
    except Exception:
        pass
    try:
        mem = {}
        with open("/proc/meminfo") as f:
            for line in f:
                if ":" in line:
                    k, v = line.split(":", 1)
                    mem[k.strip()] = int(v.strip().split()[0])
        total = mem.get("MemTotal", 0)
        avail = mem.get("MemAvailable", mem.get("MemFree", 0))
        used = max(0, total - avail)
        stats["ram_total"] = total * 1024
        stats["ram_used"] = used * 1024
        stats["ram_pct"] = round(100.0 * used / total, 1) if total else 0.0
    except Exception:
        pass
    try:
        st = os.statvfs("/")
        total = st.f_blocks * st.f_frsize
        free = st.f_bavail * st.f_frsize
        used = total - free
        stats["disk_total"] = total
        stats["disk_used"] = used
        stats["disk_pct"] = round(100.0 * used / total, 1) if total else 0.0
    except Exception:
        pass
    try:
        with open("/proc/uptime") as f:
            secs = float(f.read().split()[0])
        stats["uptime_secs"] = int(secs)
        d = int(secs // 86400)
        h = int((secs % 86400) // 3600)
        m = int((secs % 3600) // 60)
        if d > 0:
            stats["uptime_human"] = f"{d}d {h}h {m}m"
        elif h > 0:
            stats["uptime_human"] = f"{h}h {m}m"
        else:
            stats["uptime_human"] = f"{m}m"
    except Exception:
        pass
    try:
        with open("/proc/loadavg") as f:
            a, b, c = f.read().split()[:3]
            stats["load1"] = float(a)
            stats["load5"] = float(b)
            stats["load15"] = float(c)
    except Exception:
        pass
    try:
        rx = tx = 0
        with open("/proc/net/dev") as f:
            for line in f:
                if ":" not in line:
                    continue
                name, rest = line.split(":", 1)
                if name.strip() == "lo":
                    continue
                cols = rest.split()
                if len(cols) >= 9:
                    rx += int(cols[0])
                    tx += int(cols[8])
        stats["net_rx"] = rx
        stats["net_tx"] = tx
    except Exception:
        pass
    return stats


def human_bytes(n):
    n = float(n or 0)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or unit == "TB":
            return f"{n:.1f} {unit}" if unit != "B" else f"{int(n)} B"
        n /= 1024
    return f"{n:.1f} TB"


def user_exp_info(u, shadow, today):
    """(días_str, badge, badge_cls, dias_int_or_None, exp_date_str)."""
    pw_hash, exp_field = shadow.get(u, ("", ""))
    if not exp_field.strip().lstrip("-").isdigit():
        return "Ilimitado", "CLIENTE", "c-ok", None, "Ilimitado"
    dias = int(exp_field) - today
    exp_date = (datetime.fromtimestamp(0) + timedelta(days=int(exp_field))).strftime("%Y-%m-%d")
    if dias <= 0:
        return "Expirado", "EXPIRADO", "c-danger", dias, exp_date
    if dias <= 2:
        return f"{dias} Días", "DEMO", "c-warn", dias, exp_date
    return f"{dias} Días", "CLIENTE", "c-ok", dias, exp_date


def build_client_text(u, password, days_str, limit, exp_date, host=None):
    """Texto listo para enviar al cliente (SSH)."""
    dom = (get_domain() if host is None else host) or "IP_OU_DOMINIO_DA_VPS"
    pass_line = password if password else panel_text("(la contraseña que configuraste)")
    return (
        f"━━━━━━━━━━━━━━━━━━━━\n"
        f"  {panel_text('DATOS DE ACCESO SSH')}\n"
        f"━━━━━━━━━━━━━━━━━━━━\n"
        f"Host / IP : {dom}\n"
        f"{panel_text('Puerto')} : 22\n"
        f"{panel_text('Usuario')} : {u}\n"
        f"{panel_text('Clave')} : {pass_line}\n"
        f"{panel_text('Límite')} : {panel_text(f'{limit} conexión(es)')}\n"
        f"{panel_text('Vence')} : {exp_date} ({panel_text(days_str)})\n"
        f"━━━━━━━━━━━━━━━━━━━━\n"
        f"Apps: HTTP Injector · Stickies · NapsternetV · v2rayNG\n"
    )


# ──────────────────────────────────────────────────────────────
#  RUTAS
# ──────────────────────────────────────────────────────────────
def ssh_cards_snapshot():
    users = managed_users()
    shadow = shadow_info()
    conn_map = connections_by_user()
    today = int(time.time() // 86400)

    total_users = 0
    online_count = 0
    blocked_count = 0
    expirados_count = 0
    user_cards = ""
    client_host = get_domain(lookup=False) if users else ""
    deferred_host = "" if client_host else " data-ssh-lookup"

    for u in users:
        total_users += 1
        pw_hash, _ = shadow.get(u, ("", ""))
        dias_restantes, badge, badge_cls, dias_int, exp_date = user_exp_info(u, shadow, today)
        if badge == "EXPIRADO":
            expirados_count += 1

        is_locked = pw_hash.startswith("!")
        conns = conn_map.get(u, 0)
        limit = read_limit(u)

        if limit > 0:
            conn_txt = f"{conns} / {limit}"
            conn_cls = "c-danger" if conns > limit else ("c-warn" if conns == limit else "c-ok")
        else:
            conn_txt = f"{conns} / ∞"
            conn_cls = "c-ok" if conns > 0 else "c-muted"

        uq = quote(u, safe="")
        if is_locked:
            status_text = "BLOQUEADO"; status_cls = "c-danger"; blocked_count += 1
            action_btn = post_btn(f"/action/unlock/{uq}", "Desbloquear", "btn-orange")
        else:
            if conns > 0:
                status_text = "ONLINE"; status_cls = "c-ok"; online_count += 1
            else:
                status_text = "OFFLINE"; status_cls = "c-muted"
            action_btn = post_btn(f"/action/lock/{uq}", "Bloquear", "btn-orange")

        renew_btn = post_btn(f"/action/renew/{uq}", "+30 días", "btn-primary")
        delete_btn = (f'<button type="button" class="btn btn-red" '
                      f'data-delete-ssh="{escape(u, quote=True)}">Excluir</button>')
        name = escape(u)
        days_val = max(1, dias_int) if dias_int is not None and dias_int > 0 else 30
        limit_val = limit if limit > 0 else 1
        client_txt = escape(build_client_text(u, "", dias_restantes, limit if limit > 0 else "∞", exp_date, host=client_host), quote=True)
        user_cards += f"""
        <div class="card ssh-card" data-name="{name.lower()}">
            <div class="u-head">
                <div class="avatar" translate="no" aria-hidden="true">{name[:1].upper()}</div>
                <div class="ssh-title"><h4 class="u-name" translate="no">{name}</h4>
                    <span class="dot {status_cls}">{status_text}</span></div>
                <span class="tag {badge_cls}">{badge}</span>
            </div>
            <dl class="ssh-facts">
                <div><dt>Conexões</dt><dd class="conn {conn_cls}">{conn_txt}</dd></div>
                <div><dt>Validade</dt><dd>{dias_restantes}</dd></div>
            </dl>
            <details class="ssh-options">
                <summary aria-label="Ações: {name}">Ações <span aria-hidden="true">⌄</span></summary>
                <div class="actions four">
                    <button type="button" class="btn btn-ghost" data-open-edit
                        data-user="{name}" data-days="{days_val}" data-limit="{limit_val}">Editar</button>
                    <button type="button" class="btn btn-primary" data-copy="{client_txt}"{deferred_host}>Dados</button>
                    {renew_btn}{action_btn}{delete_btn}
                </div>
            </details>
        </div>
        """

    return (user_cards or '<div class="empty">Nenhuma conta SSH cadastrada.</div>',
            {"total": total_users, "online": online_count,
             "blocked": blocked_count, "expired": expirados_count})


@app.route('/')
@requires_auth
def index():
    usr_html, ssh_counts = ssh_cards_snapshot()
    total_users = ssh_counts["total"]
    online_count = ssh_counts["online"]
    blocked_count = ssh_counts["blocked"]
    expirados_count = ssh_counts["expired"]

    # Revendedores
    reseller_cards = ""
    reseller_count = 0
    res_file = os.path.join(BOT_DIR, "resellers.txt")
    if os.path.exists(res_file):
        with open(res_file, "r") as f:
            for line in f:
                if ":" in line:
                    r_id, creds = line.strip().split(":", 1)
                    reseller_count += 1
                    reseller_cards += f"""
                    <div class="card">
                        <div class="u-head">
                            <div class="avatar" style="background:var(--warn)">R</div>
                            <div><h4 class="u-name">ID: {escape(r_id)}</h4><div class="u-sub">Bot Telegram</div></div>
                            <span class="tag c-warn">RESELLER</span>
                        </div>
                        <div class="row"><span>Créditos disponibles</span><span class="credits">{escape(creds)}</span></div>
                    </div>
                    """

    # Cuentas V2Ray / VMess
    v2_cards = ""
    # A expiração do Xray já é tratada pelo worker em segundo plano.
    v2_items = [it for it in load_v2() if isinstance(it, dict) and UUID_RE.match(str(it.get("uuid", "")))]
    for it in reversed(v2_items):
        nm = escape(str(it.get("name", "")))
        uid = str(it["uuid"])
        link = escape(str(it.get("link", "")), quote=True)
        created = escape(str(it.get("created", "")))
        left = v2_days_left(it)
        proto_lbl = "VLESS" if v2_proto(it) == "vless" else "VMess"
        if it.get("blocked"):
            tag_cls, tag_txt = "c-warn", "BLOQUEADA"
            exp_txt = escape(str(it.get("expires") or "—"))
        elif not it.get("expires"):
            tag_cls, tag_txt = "c-warn", "SIN XRAY"
            exp_txt = "Sin vencimiento · no registrada en Xray"
        elif not it.get("active", True) or (left is not None and left < 0):
            tag_cls, tag_txt = "c-danger", "VENCIDA"
            exp_txt = f"{escape(str(it['expires']))} (vencida)"
        else:
            tag_cls, tag_txt = "c-ok", "ACTIVA"
            exp_txt = f"{escape(str(it['expires']))} ({left} d)" if left is not None else escape(str(it["expires"]))
        can_block = bool(it.get("blocked")) or tag_txt == "ACTIVA"
        v2_blk = post_btn(f"/v2ray/block/{uid}", "Desbloquear" if it.get("blocked") else "Bloquear", "btn-orange",
                          None if it.get("blocked") else "¿Bloquear esta cuenta? Dejará de conectar hasta que la desbloquees.") if can_block else ""
        v2_del = post_btn(f"/v2ray/delete/{uid}", "Eliminar", "btn-red",
                          "¿Eliminar esta cuenta? También se quitará del servidor Xray y dejará de conectar.")
        v2_cards += f"""
        <div class="card" data-name="{nm.lower()}">
            <div class="u-head">
                <div class="avatar">V</div>
                <div><h4 class="u-name" translate="no">{nm}</h4><div class="u-sub">{proto_lbl} · WS 443 TLS / 80</div></div>
                <span class="tag {tag_cls}">{tag_txt}</span>
            </div>
            <div class="row"><span>UUID</span><span class="mono">{uid[:8]}…{uid[-4:]}</span></div>
            <div class="row"><span>Creada</span><strong>{created}</strong></div>
            <div class="row"><span>Vence</span><strong>{exp_txt}</strong></div>
            <div class="actions">
                <button type="button" class="btn btn-primary" data-copy="{link}">Enlace</button>
                <a class="btn btn-yellow" href="/v2ray/qr/{uid}">QR</a>
                {v2_del}
            </div>
            <div style="display:flex;gap:8px;margin-top:8px;align-items:stretch">
                <form method="POST" action="/v2ray/renew/{uid}" style="flex:1;display:flex;gap:6px;margin:0">
                    {csrf_input()}
                    <input type="number" name="days" placeholder="días" min="1" max="3650" required aria-label="Días a sumar" style="min-width:0;flex:1">
                    <button type="submit" class="btn btn-success">Renovar</button>
                </form>
                {v2_blk}
            </div>
        </div>
        """

    # Estadísticas propias de V2Ray
    now_dt = datetime.now()
    v2_today = v2_week = 0
    for it in v2_items:
        try:
            ts = datetime.strptime(str(it.get("created", "")), "%Y-%m-%d %H:%M")
        except ValueError:
            continue
        if ts.date() == now_dt.date():
            v2_today += 1
        if now_dt - ts <= timedelta(days=7):
            v2_week += 1

    empty_res = '<div class="empty">No hay revendedores registrados.</div>'
    empty_v2 = '<div class="empty">Aún no hay cuentas V2Ray creadas desde el panel.</div>'
    res_html = reseller_cards if reseller_cards else empty_res
    v2_html = v2_cards if v2_cards else empty_v2

    drawer = f"""
        <div class="drawer-overlay" id="drawerOv"></div>
        <aside class="drawer" id="drawer" aria-label="Navegación" aria-hidden="true">
            <div class="drawer-head">
                <div class="drawer-brand"><span class="brand-ic">{I_SHIELD}</span>Menú</div>
                <button type="button" class="modal-x" id="drawerClose" aria-label="Cerrar menú">×</button>
            </div>
            <div class="side-title">Cuentas</div>
            <button type="button" class="nav-item" data-nav="all">{I_GRID}<span>Visão geral</span></button>
            <button type="button" class="nav-item" data-nav="ssh">{I_TERM}<span>Usuários SSH</span><span class="n" data-ssh-count="total">{total_users}</span></button>
            <button type="button" class="nav-item" data-nav="v2ray">{I_BOLT}<span>Cuentas V2Ray</span><span class="n">{len(v2_items)}</span></button>
            <button type="button" class="nav-item" data-nav="resellers">{I_RESELL}<span>Revendedores</span></button>
            <div class="side-title" style="margin-top:10px">Sistema</div>
            <button type="button" class="nav-item" data-nav="monitor">{I_ONLINE}<span>Monitor VPS</span></button>
            <button type="button" class="nav-item" data-nav="services">{I_SERVER}<span>Conexões e portas</span></button>
            <button type="button" class="nav-item" data-nav="bot">{I_BOLT}<span>Bot oficial</span></button>
            <div class="drawer-foot">
                <div style="margin-bottom:10px">Sesión: <strong translate="no">{escape(get_panel_user())}</strong></div>
                <button type="button" class="btn btn-ghost btn-block" data-open="modalPass" style="margin-bottom:8px">Cambiar contraseña</button>
                <form method="POST" action="/logout" data-session-form="Encerrando sessão…">{csrf_input()}<button type="submit" class="btn btn-danger btn-block">{I_LOGOUT} Cerrar sesión</button></form>
            </div>
        </aside>
    """

    # Datos listos para el cliente (tras crear/editar)
    share_html = ""
    share_user, share_txt = _take_share()
    if share_txt:
        share_esc = escape(share_txt)
        share_attr = escape(share_txt, quote=True)
        share_html = f"""
        <div class="card share-card" id="shareCard">
            <div class="modal-head" style="margin-bottom:10px">
                <h3>Datos para el cliente{(' · ' + escape(str(share_user))) if share_user else ''}</h3>
                <button type="button" class="modal-x" onclick="document.getElementById('shareCard').remove()" aria-label="Cerrar">×</button>
            </div>
            <textarea readonly id="shareBox" rows="12">{share_esc}</textarea>
            <div class="result-actions">
                <button type="button" class="btn btn-primary" data-copy="{share_attr}">Copiar texto</button>
                <button type="button" class="btn btn-ghost" onclick="document.getElementById('shareCard').remove()">Cerrar</button>
            </div>
        </div>
        """

    # Stats iniciales del monitor
    st = system_stats(sample_cpu=False)
    def bar_cls(pct):
        if pct >= 90:
            return "c-danger"
        if pct >= 70:
            return "c-warn"
        return "c-ok"

    body = f"""
        {share_html}
        <div class="toast-container" id="liveSshNotice"></div>
        <section class="view console-hero" data-view="overview" aria-labelledby="overviewTitle">
            <div class="console-bar">
                <div><p class="console-kicker">VPS-MANAGER / CONSOLE</p><h1 id="overviewTitle">Visão geral</h1></div>
                <span class="console-time" id="overviewUptime">Ativo há {escape(st['uptime_human'])}</span>
            </div>
            <div class="console-metrics">
                <div class="console-metric"><div class="console-metric-head">CPU <output id="overviewCpu">—</output></div>
                    <progress id="overviewBarCpu" aria-label="Uso de CPU" max="100"></progress></div>
                <div class="console-metric"><div class="console-metric-head">RAM <output id="overviewRam">{st['ram_pct']}%</output></div>
                    <progress id="overviewBarRam" aria-label="Uso de RAM" max="100" value="{st['ram_pct']}"></progress></div>
                <div class="console-metric"><div class="console-metric-head">DISCO <output id="overviewDisk">{st['disk_pct']}%</output></div>
                    <progress id="overviewBarDisk" aria-label="Uso de disco" max="100" value="{st['disk_pct']}"></progress></div>
            </div>
            <div class="console-links" aria-label="Atalhos">
                <button type="button" class="btn btn-ghost" data-nav="services">Conexões</button>
                <button type="button" class="btn btn-ghost" data-nav="monitor">Monitor</button>
                <button type="button" class="btn btn-ghost" data-nav="bot">Bot oficial</button>
            </div>
        </section>
        <section class="stats" data-stats="ssh">
            <div class="stat ok"><div class="stat-ic">{I_ONLINE}</div><div><div class="stat-num" data-ssh-count="online">{online_count}</div><div class="stat-lbl">Online</div></div></div>
            <div class="stat warn"><div class="stat-ic">{I_CLOCK}</div><div><div class="stat-num" data-ssh-count="expired">{expirados_count}</div><div class="stat-lbl">Vencidas</div></div></div>
            <div class="stat danger"><div class="stat-ic">{I_BAN}</div><div><div class="stat-num" data-ssh-count="blocked">{blocked_count}</div><div class="stat-lbl">Bloqueadas</div></div></div>
            <div class="stat accent"><div class="stat-ic">{I_USERS}</div><div><div class="stat-num" data-ssh-count="total">{total_users}</div><div class="stat-lbl">Contas SSH</div></div></div>
        </section>
        <section class="stats three" data-stats="v2ray">
            <div class="stat accent"><div class="stat-ic">{I_BOLT22}</div><div><div class="stat-num">{len(v2_items)}</div><div class="stat-lbl">Cuentas V2Ray</div></div></div>
            <div class="stat ok"><div class="stat-ic">{I_CAL}</div><div><div class="stat-num">{v2_today}</div><div class="stat-lbl">Creadas hoy</div></div></div>
            <div class="stat warn"><div class="stat-ic">{I_CLOCK}</div><div><div class="stat-num">{v2_week}</div><div class="stat-lbl">Últimos 7 días</div></div></div>
        </section>

        <div class="searchbar" id="searchWrap"><div class="search">{I_SEARCH}<input type="text" id="search" placeholder="Buscar conta SSH ou Xray…" autocomplete="off"></div></div>

        <div class="modal" id="modalSsh" role="dialog" aria-modal="true" aria-labelledby="tSsh">
            <form class="modal-box" action="/create_ssh" method="POST" autocomplete="off">
                {csrf_input()}
                <div class="modal-head"><h3 id="tSsh">Crear cuenta SSH</h3><button type="button" class="modal-x" data-close aria-label="Cerrar">×</button></div>
                <div class="fields">
                    <div><label for="u1">Usuario</label><input id="u1" type="text" name="user" placeholder="usuario" maxlength="32" pattern="[a-z_][a-z0-9_\\-]{{2,31}}" title="3 a 32 caracteres: minúsculas, números, _ o -" required></div>
                    <div><label for="p1">Contraseña</label><input id="p1" type="password" name="pass" placeholder="Contraseña" minlength="4" maxlength="64" required></div>
                    <div><label for="d1">Días de duración</label><input id="d1" type="number" name="days" placeholder="30" min="1" max="3650" required></div>
                    <div><label for="l1">Límite de conexiones</label><input id="l1" type="number" name="limit" placeholder="1" min="1" max="1000" required></div>
                    <div class="full modal-foot">
                        <button type="button" class="btn btn-ghost" data-close>Cancelar</button>
                        <button type="submit" class="btn btn-success">Crear SSH</button>
                    </div>
                </div>
            </form>
        </div>

        <div class="modal" id="modalEdit" role="dialog" aria-modal="true" aria-labelledby="tEdit">
            <form class="modal-box" id="formEdit" method="POST" autocomplete="off">
                {csrf_input()}
                <div class="modal-head"><h3 id="tEdit">Editar cuenta SSH</h3><button type="button" class="modal-x" data-close aria-label="Cerrar">×</button></div>
                <div class="fields">
                    <div class="full"><label>Usuario</label><input type="text" id="editUserLabel" disabled></div>
                    <div class="full"><label for="ePass">Nueva contraseña <span class="muted">(dejar vacío = no cambiar)</span></label>
                        <input id="ePass" type="password" name="pass" placeholder="Opcional" minlength="4" maxlength="64"></div>
                    <div><label for="eDays">Días restantes (exactos)</label>
                        <input id="eDays" type="number" name="days" min="1" max="3650" required></div>
                    <div><label for="eLimit">Límite de conexiones</label>
                        <input id="eLimit" type="number" name="limit" min="1" max="1000" required></div>
                    <div class="full modal-foot">
                        <button type="button" class="btn btn-ghost" data-close>Cancelar</button>
                        <button type="submit" class="btn btn-primary">Guardar cambios</button>
                    </div>
                </div>
            </form>
        </div>

        <dialog class="modal-box delete-dialog" id="modalDeleteSsh" aria-labelledby="tDeleteSsh" aria-describedby="dDeleteSsh">
            <form id="formDeleteSsh" method="POST">
                {csrf_input()}
                <div class="modal-head"><span class="delete-icon" aria-hidden="true">!</span><h3 id="tDeleteSsh">Excluir conta SSH?</h3></div>
                <p class="delete-copy" id="dDeleteSsh">A conta <strong id="deleteSshUser"></strong> perderá o acesso SSH. Esta ação não pode ser desfeita.</p>
                <p id="deleteSshError" class="alert alert-err" role="alert" hidden></p>
                <div class="modal-foot">
                    <button type="button" class="btn btn-ghost" id="cancelDeleteSsh" autofocus>Cancelar</button>
                    <button type="submit" class="btn btn-red" id="confirmDeleteSsh" disabled>Excluir conta</button>
                </div>
            </form>
        </dialog>

        <div class="modal" id="modalPass" role="dialog" aria-modal="true" aria-labelledby="tPass">
            <form class="modal-box" action="/change_password" method="POST" autocomplete="off">
                {csrf_input()}
                <div class="modal-head"><h3 id="tPass">Cambiar contraseña del panel</h3><button type="button" class="modal-x" data-close aria-label="Cerrar">×</button></div>
                <div class="fields">
                    <div class="full"><label for="curPass">Contraseña actual</label>
                        <input id="curPass" type="password" name="current" required autocomplete="current-password"></div>
                    <div class="full"><label for="newPass">Nueva contraseña</label>
                        <input id="newPass" type="password" name="new" minlength="6" maxlength="256" required autocomplete="new-password"
                               placeholder="Mínimo 6 caracteres, sin espacios"></div>
                    <div class="full"><label for="newPass2">Repetir nueva contraseña</label>
                        <input id="newPass2" type="password" name="confirm" minlength="6" maxlength="256" required autocomplete="new-password"></div>
                    <p class="muted" style="margin:0;font-size:12px;grid-column:1/-1">Se guarda con hash PBKDF2-SHA256 en el servidor (nunca en texto plano).</p>
                    <div class="full modal-foot">
                        <button type="button" class="btn btn-ghost" data-close>Cancelar</button>
                        <button type="submit" class="btn btn-primary">Guardar</button>
                    </div>
                </div>
            </form>
        </div>

        <div class="modal" id="modalV2" role="dialog" aria-modal="true" aria-labelledby="tV2">
            <form class="modal-box" action="/create_v2ray" method="POST" autocomplete="off">
                {csrf_input()}
                <div class="modal-head"><h3 id="tV2">Crear cuenta V2Ray</h3><button type="button" class="modal-x" data-close aria-label="Cerrar">×</button></div>
                <div class="fields">
                    <div><label for="u2">Nombre descriptivo</label><input id="u2" type="text" name="user" placeholder="ej: carlos" maxlength="40" required></div>
                    <div><label for="d2">Días de duración</label><input id="d2" type="number" name="days" placeholder="30" min="1" max="3650" value="30" required></div>
                    <div class="full"><label for="p2">Protocolo</label><select id="p2" name="proto" style="width:100%;padding:11px 12px;border-radius:10px;border:1px solid var(--border);background:var(--surface-2);color:var(--text)"><option value="vmess">VMess</option><option value="vless">VLESS</option></select></div>
                    <div class="full modal-foot">
                        <button type="button" class="btn btn-ghost" data-close>Cancelar</button>
                        <button type="submit" class="btn btn-primary">Crear cuenta</button>
                    </div>
                </div>
            </form>
        </div>

        <div class="view" data-view="ssh">
            <div class="section-head">
                <h2 class="section-title">Contas SSH <span class="count" data-ssh-count="total">{total_users}</span></h2>
                <button type="button" class="btn btn-success" data-open="modalSsh">＋ Criar SSH</button>
            </div>
            <section class="grid" id="userGrid" aria-label="Lista de contas SSH">{usr_html}</section>
        </div>

        <div class="view" data-view="v2ray">
            <div class="section-head">
                <h2 class="section-title">Cuentas V2Ray <span class="count">{len(v2_items)}</span></h2>
                <button type="button" class="btn btn-primary" data-open="modalV2">＋ Crear V2Ray</button>
            </div>
            <section class="grid" id="v2Grid">{v2_html}</section>
        </div>

        <div class="view" data-view="resellers">
            <div class="section-head"><h2 class="section-title">Revendedores</h2></div>
            <section class="grid">{res_html}</section>
        </div>

        <div class="view" data-view="monitor">
            <div class="section-head">
                <h2 class="section-title">Monitor del VPS</h2>
                <button type="button" class="btn btn-ghost" id="statsRefresh">Actualizar</button>
            </div>
            <div class="stats" id="monStats">
                <div class="stat accent"><div class="stat-ic">{I_BOLT22}</div><div>
                    <div class="stat-num" id="mCpu">{st['cpu']}%</div>
                    <div class="stat-lbl">CPU · load {st['load1']:.2f}</div>
                </div></div>
                <div class="stat ok"><div class="stat-ic">{I_SERVER}</div><div>
                    <div class="stat-num" id="mRam">{st['ram_pct']}%</div>
                    <div class="stat-lbl">RAM · <span id="mRamTxt">{human_bytes(st['ram_used'])} / {human_bytes(st['ram_total'])}</span></div>
                </div></div>
                <div class="stat warn"><div class="stat-ic">{I_GRID}</div><div>
                    <div class="stat-num" id="mDisk">{st['disk_pct']}%</div>
                    <div class="stat-lbl">Disco · <span id="mDiskTxt">{human_bytes(st['disk_used'])} / {human_bytes(st['disk_total'])}</span></div>
                </div></div>
                <div class="stat ok"><div class="stat-ic">{I_CLOCK}</div><div>
                    <div class="stat-num" id="mUp" style="font-size:20px">{st['uptime_human']}</div>
                    <div class="stat-lbl">Uptime</div>
                </div></div>
            </div>
            <div class="grid" style="margin-top:14px">
                <div class="card">
                    <h3>Uso de recursos</h3>
                    <div class="mon-row"><span>CPU</span><strong id="mCpu2">{st['cpu']}%</strong></div>
                    <div class="meter {bar_cls(st['cpu'])}"><i id="bCpu" style="--w:{st['cpu']}%"></i></div>
                    <div class="mon-row"><span>RAM</span><strong id="mRam2">{st['ram_pct']}%</strong></div>
                    <div class="meter {bar_cls(st['ram_pct'])}"><i id="bRam" style="--w:{st['ram_pct']}%"></i></div>
                    <div class="mon-row"><span>Disco</span><strong id="mDisk2">{st['disk_pct']}%</strong></div>
                    <div class="meter {bar_cls(st['disk_pct'])}"><i id="bDisk" style="--w:{st['disk_pct']}%"></i></div>
                    <div class="mon-row" style="margin-top:12px"><span>Load average</span>
                        <strong id="mLoad">{st['load1']:.2f} · {st['load5']:.2f} · {st['load15']:.2f}</strong></div>
                </div>
                <div class="card">
                    <h3>Tráfico de red (total)</h3>
                    <div class="mon-row"><span>Recibido (RX)</span><strong id="mRx">{human_bytes(st['net_rx'])}</strong></div>
                    <div class="mon-row"><span>Enviado (TX)</span><strong id="mTx">{human_bytes(st['net_tx'])}</strong></div>
                    <div class="mon-row"><span>Total</span><strong id="mNet">{human_bytes(st['net_rx'] + st['net_tx'])}</strong></div>
                    <p class="muted" style="margin:14px 0 0;font-size:13px">Los contadores son acumulados desde el arranque del sistema. La vista se actualiza sola cada 5 s.</p>
                    <canvas id="netChart" width="400" height="120" style="width:100%;margin-top:12px;border-radius:8px;background:var(--surface-2)"></canvas>
                </div>
            </div>
        </div>

        <div class="view" data-view="services">
            <div class="section-head">
                <h2 class="section-title">Conexões e portas</h2>
                <button type="button" class="btn btn-ghost" id="refreshServices">Atualizar</button>
            </div>
            <p class="console-note">Estado observado dentro da VPS. Uma porta em escuta não garante acesso pela internet.</p>
            <section class="grid svc-grid" id="serviceGrid" aria-live="polite"><div class="empty">Carregando serviços…</div></section>
        </div>
        <div class="view" data-view="bot">
            <div class="section-head">
                <h2 class="section-title">Bot oficial do VPS-MANAGER</h2>
                <button type="button" class="btn btn-ghost" id="refreshOfficialBot">Atualizar status</button>
            </div>
            <section class="card">
                <p id="officialBotStatus" class="dot c-muted" role="status">Consultando…</p>
                <p>Gerencia contas SSH e Xray pelo Telegram.</p>
                <p class="console-note">Para instalar, atualizar, ligar ou desligar: <code>menusssh → [11] BOT OFICIAL DO TELEGRAM</code>.</p>
            </section>
        </div>
    """
    return page("Panel", body, nav=drawer)

@app.route('/create_ssh', methods=['POST'])
@requires_auth
@csrf_protect
def create_ssh():
    u = (request.form.get('user') or "").strip()
    p = (request.form.get('pass') or "").strip()
    d = (request.form.get('days') or "").strip()
    l = (request.form.get('limit') or "").strip()

    if not USER_RE.match(u):
        toast("err", "Usuario inválido: usa 3 a 32 caracteres en minúsculas, números, _ o -.")
        return redirect(url_for('index'))
    if not (4 <= len(p) <= 64) or any(ord(c) < 32 or ord(c) == 127 for c in p):
        toast("err", "La contraseña debe tener entre 4 y 64 caracteres, sin saltos de línea.")
        return redirect(url_for('index'))
    if not (d.isdigit() and 1 <= int(d) <= 3650):
        toast("err", "Los días deben ser un número entre 1 y 3650.")
        return redirect(url_for('index'))
    if not (l.isdigit() and 1 <= int(l) <= 1000):
        toast("err", "El límite de conexiones debe ser un número entre 1 y 1000.")
        return redirect(url_for('index'))
    try:
        pwd.getpwnam(u)
        toast("err", f"El usuario '{u}' ya existe en el sistema.")
        return redirect(url_for('index'))
    except KeyError:
        pass

    exp_date = (datetime.now() + timedelta(days=int(d))).strftime("%Y-%m-%d")
    code, out = run(["useradd", "-e", exp_date, "-s", "/bin/false", "-M", u])
    if code != 0:
        toast("err", f"No se pudo crear el usuario: {out}")
        return redirect(url_for('index'))
    code, out = run(["chpasswd"], stdin=f"{u}:{p}\n")
    if code != 0:
        run(["userdel", "-f", u])
        toast("err", f"No se pudo asignar la contraseña: {out}")
        return redirect(url_for('index'))

    banner_warn = ""
    try:
        with open(os.path.join(BASE_DIR, f"limite_{u}"), "w") as f:
            f.write(l + "\n")
        banner = write_banner(u, exp_date, d, l)
        ok, msg = edit_sshd_config(
            lambda txt: strip_match(txt, u).rstrip("\n") + f"\n\nMatch User {u}\nBanner {banner}\n")
        if not ok:
            audit(f"CREATE_SSH {u} (banner no aplicado: {msg})")
            banner_warn = " (banner no aplicado)"
    except Exception as e:
        audit(f"CREATE_SSH {u} (aviso: {e})")
        banner_warn = " (aviso en banner)"

    audit(f"CREATE_SSH {u} dias={d} limite={l}")
    _queue_share(u, build_client_text(u, p, f"{d} Días", l, exp_date))
    toast("ok", f"Usuario SSH '{u}' creado con éxito{banner_warn}. Copia los datos abajo.")
    return redirect(url_for('index'))

@app.route('/create_v2ray', methods=['POST'])
@requires_auth
@csrf_protect
def create_v2ray():
    name = (request.form.get('user') or "").strip()
    if not NAME_RE.match(name):
        toast("err", "Nombre inválido: usa hasta 40 caracteres (letras, números, espacio, . _ -).")
        return redirect(url_for('index'))
    try:
        days = int((request.form.get('days') or "30").strip())
    except ValueError:
        days = 0
    if not (1 <= days <= 3650):
        toast("err", "Los días deben estar entre 1 y 3650.")
        return redirect(url_for('index'))

    proto = "vless" if (request.form.get('proto') or "vmess").lower() == "vless" else "vmess"
    dom = get_domain()
    if not dom:
        toast("err", "No se pudo obtener el dominio o la IP del servidor.")
        return redirect(url_for('index'))

    v_uuid = str(uuid.uuid4())
    expires = (date.today() + timedelta(days=days)).isoformat()
    # El email de Xray es solo una etiqueta; la identidad real es el UUID.
    email = name.replace(" ", "_")

    with v2_lock():
        items = load_v2()
        if any(isinstance(it, dict) and v2_proto(it) == proto and str(it.get("name", "")).lower() == name.lower() for it in items):
            toast("err", f"Ya existe una cuenta {proto.upper()} llamada '{name}'.")
            return redirect(url_for('index'))
        try:
            xray_add_client(proto, v_uuid, email)   # 1) registrar en Xray (valida y reinicia)
        except XrayError as e:
            audit(f"CREATE_V2RAY_FAIL {name} {e}")
            toast("err", f"No se pudo registrar la cuenta en Xray: {e}")
            return redirect(url_for('index'))
        mk = vless_link if proto == "vless" else vmess_link
        items.append({"name": name, "uuid": v_uuid, "protocol": proto,
                      "link": mk(f"{name}-TLS", dom, v_uuid, True),
                      "link_ntls": mk(f"{name}-NTLS", dom, v_uuid, False),
                      "created": datetime.now().strftime("%Y-%m-%d %H:%M"),
                      "days": days, "expires": expires, "active": True})
        try:
            save_v2(items)                          # 2) guardar en el panel
        except Exception as e:
            try:
                xray_remove_clients([v_uuid])      # no dejar un UUID huérfano en Xray
            except XrayError:
                pass
            toast("err", f"No se pudo guardar la cuenta V2Ray: {e}")
            return redirect(url_for('index'))
    audit(f"CREATE_V2RAY {proto} {name} {v_uuid} dias={days} expira={expires}")
    toast("ok", f"Cuenta {proto.upper()} '{name}' creada y activa en Xray hasta {expires}.")
    return redirect(url_for('index'))

@app.route('/v2ray/delete/<vid>', methods=['POST'])
@requires_auth
@csrf_protect
def v2ray_delete(vid):
    if not UUID_RE.match(vid):
        toast("err", "UUID inválido.")
        return redirect(url_for('index'))
    with v2_lock():
        try:
            xray_remove_clients([vid])              # primero Xray: si falla, la cuenta se conserva
        except XrayError as e:
            audit(f"DELETE_V2RAY_FAIL {vid} {e}")
            toast("err", f"No se pudo quitar la cuenta de Xray (no se borró): {e}")
            return redirect(url_for('index'))
        items = [it for it in load_v2() if isinstance(it, dict) and it.get("uuid") != vid]
        save_v2(items)
    audit(f"DELETE_V2RAY {vid}")
    toast("ok", "Cuenta V2Ray eliminada del panel y de Xray.")
    return redirect(url_for('index'))

@app.route('/v2ray/renew/<vid>', methods=['POST'])
@requires_auth
@csrf_protect
def v2ray_renew(vid):
    if not UUID_RE.match(vid):
        toast("err", "UUID inválido.")
        return redirect(url_for('index'))
    try:
        days = int((request.form.get('days') or "").strip())
    except ValueError:
        days = 0
    if not (1 <= days <= 3650):
        toast("err", "Los días deben estar entre 1 y 3650.")
        return redirect(url_for('index'))
    with v2_lock():
        items = load_v2()
        it = next((x for x in items if isinstance(x, dict) and x.get("uuid") == vid), None)
        if not it:
            toast("err", "Cuenta V2Ray no encontrada.")
            return redirect(url_for('index'))
        base = date.today()
        try:
            cur = datetime.strptime(str(it.get("expires", "")), "%Y-%m-%d").date()
            if cur > base:
                base = cur          # se suma sobre el vencimiento vigente, no sobre hoy
        except ValueError:
            pass
        new_exp = (base + timedelta(days=days)).isoformat()
        blocked = bool(it.get("blocked"))
        if not blocked:
            try:
                xray_add_client(v2_proto(it), vid, str(it.get("name", "")).replace(" ", "_"))   # reactiva si había vencido
            except XrayError as e:
                audit(f"RENEW_V2RAY_FAIL {vid} {e}")
                toast("err", f"No se pudo reactivar la cuenta en Xray: {e}")
                return redirect(url_for('index'))
            it["active"] = True
        it["expires"] = new_exp
        try:
            save_v2(items)
        except Exception as e:
            toast("err", f"No se pudo guardar la renovación: {e}")
            return redirect(url_for('index'))
    audit(f"RENEW_V2RAY {vid} +{days}d -> {new_exp}")
    if blocked:
        toast("warn", f"Vencimiento actualizado a {new_exp}, pero la cuenta sigue BLOQUEADA: desbloquéala para que conecte.")
    else:
        toast("ok", f"Cuenta renovada hasta {new_exp}.")
    return redirect(url_for('index'))

@app.route('/v2ray/block/<vid>', methods=['POST'])
@requires_auth
@csrf_protect
def v2ray_block(vid):
    if not UUID_RE.match(vid):
        toast("err", "UUID inválido.")
        return redirect(url_for('index'))
    with v2_lock():
        items = load_v2()
        it = next((x for x in items if isinstance(x, dict) and x.get("uuid") == vid), None)
        if not it:
            toast("err", "Cuenta V2Ray no encontrada.")
            return redirect(url_for('index'))
        if not it.get("expires"):
            toast("err", "Cuenta antigua que nunca estuvo en Xray: elimínala y créala de nuevo.")
            return redirect(url_for('index'))
        try:
            if not it.get("blocked"):
                xray_remove_clients([vid])
                it["blocked"], it["active"] = True, False
                msg = ("ok", "Cuenta bloqueada: ya no puede conectar.")
            else:
                left = v2_days_left(it)
                if left is not None and left < 0:
                    it["blocked"], it["active"] = False, False
                    msg = ("warn", "Cuenta desbloqueada pero VENCIDA: renuévala para activarla.")
                else:
                    xray_add_client(v2_proto(it), vid, str(it.get("name", "")).replace(" ", "_"))
                    it["blocked"], it["active"] = False, True
                    msg = ("ok", "Cuenta desbloqueada y activa en Xray.")
        except XrayError as e:
            audit(f"BLOCK_V2RAY_FAIL {vid} {e}")
            toast("err", f"No se pudo cambiar el estado en Xray (sin cambios): {e}")
            return redirect(url_for('index'))
        save_v2(items)
    audit(f"BLOCK_TOGGLE_V2RAY {vid} blocked={it['blocked']}")
    toast(*msg)
    return redirect(url_for('index'))

@app.route('/v2ray/qr/<vid>')
@requires_auth
def v2ray_qr(vid):
    it = next((x for x in load_v2() if isinstance(x, dict) and x.get("uuid") == vid), None) if UUID_RE.match(vid) else None
    if not it:
        return error_page("Cuenta V2Ray no encontrada.")
    blocks = ""
    for label, key in (("TLS · puerto 443", "link"), ("NTLS · puerto 80", "link_ntls")):
        lk = str(it.get(key, ""))
        if not lk:
            continue
        svg = qr_svg(lk)
        qr_html = (f'<div style="background:#fff;padding:10px;border-radius:12px;display:inline-block;max-width:100%">{svg}</div>'
                   if svg else '<div class="empty">No se pudo generar el QR (enlace demasiado largo). Usa el botón de copiar.</div>')
        blocks += (f'<div class="card" style="text-align:center"><h4 class="u-name" style="margin-bottom:10px">{label}</h4>{qr_html}'
                   f'<div class="actions two" style="margin-top:12px"><button type="button" class="btn btn-primary" '
                   f'data-copy="{escape(lk, quote=True)}">Copiar enlace</button></div></div>')
    exp = escape(str(it.get("expires") or "sin vencimiento"))
    body = (f'<div style="max-width:520px;margin:0 auto;display:grid;gap:14px">'
            f'<div class="card"><h3 class="u-name">{escape(str(it.get("name", "")))} · {v2_proto(it).upper()}</h3>'
            f'<div class="row"><span>UUID</span><span class="mono">{escape(vid)}</span></div>'
            f'<div class="row"><span>Vence</span><strong>{exp}</strong></div></div>'
            f'{blocks}<a href="/" class="btn btn-ghost">Volver al panel</a></div>')
    return Response(page("QR V2Ray", body))

def remove_ssh_banner_block(text, user, banner):
    """Retira só o bloco de banner gerado pelo painel, nunca um bloco personalizado."""
    lines = text.splitlines(keepends=True)
    starts = [i for i, line in enumerate(lines) if re.match(r"^\s*Match\s+", line, re.I)]
    remove = set()
    for start, end in zip(starts, starts[1:] + [len(lines)]):
        directives = [i for i in range(start + 1, end)
                      if lines[i].strip() and not lines[i].lstrip().startswith("#")]
        if (lines[start].split() == ["Match", "User", user] and len(directives) == 1
                and lines[directives[0]].split() == ["Banner", banner]):
            remove.update((start, directives[0]))
    updated = "".join(line for i, line in enumerate(lines) if i not in remove)
    if any(line.split()[:2] == ["Banner", banner] for line in updated.splitlines()):
        raise ValueError("O banner ainda é usado por uma regra personalizada do SSH.")
    return updated


def delete_ssh_account(user):
    # O chamador já revalidou a conta gerenciada. Não force exclusões com sessões
    # em uso e nunca remova arquivos da conta antes de confirmar a exclusão.
    code, detail = run(["userdel", "--", user], timeout=30)
    if code != 0:
        audit(f"DELETE_SSH_FAIL {user} exit={code} {str(detail)[:400]!r}")
        if code == 8:
            return "err", f"A conta '{user}' tem sessões ou processos ativos. Encerre-os e tente novamente."
        return "err", f"O sistema não confirmou a exclusão de '{user}' (código {code}). Consulte o log do painel."
    try:
        pwd.getpwnam(user)
    except KeyError:
        pass
    except OSError as e:
        audit(f"DELETE_SSH_VERIFY_FAIL {user} {str(e)[:400]!r}")
        return "err", f"Não foi possível confirmar se a conta '{user}' foi excluída. Consulte o log do painel."
    else:
        audit(f"DELETE_SSH_VERIFY_FAIL {user} account_still_exists")
        return "err", f"A conta '{user}' ainda existe. Nenhum cadastro do painel foi removido."

    banner = os.path.join(BASE_DIR, f"banner_{user}.net")
    limit = os.path.join(BASE_DIR, f"limite_{user}")
    paths = [limit]
    pending = []
    if os.path.lexists(banner):
        ok, reason = edit_sshd_config(lambda txt: remove_ssh_banner_block(txt, user, banner), reload_only=True)
        if ok:
            paths.append(banner)
        else:
            pending.append(reason)
    for path in paths:
        try:
            os.remove(path)
        except FileNotFoundError:
            pass
        except OSError as e:
            pending.append(str(e))
    if pending:
        audit(f"DELETE_SSH_CLEANUP {user} {str(pending)[:400]!r}")
        return "warn", f"Conta '{user}' excluída, mas há pendências na limpeza. Consulte o log do painel."
    audit(f"DELETE {user}")
    return "ok", f"Conta '{user}' excluída."


@app.route('/action/<cmd>/<user>', methods=['POST'])
@requires_auth
@csrf_protect
def action(cmd, user):
    # Solo cuentas normales: jamás root ni usuarios del sistema
    if cmd not in ("lock", "unlock", "delete", "renew") or user not in managed_users():
        message = ("Esta conta não existe ou não é gerenciada pelo painel." if cmd == "delete"
                   else "Acción no permitida o usuario inexistente.")
        if cmd == "delete" and wants_panel_json():
            return jsonify(kind="err", message=panel_text(message)), 404
        toast("err", message)
        return redirect(url_for('index'))

    if cmd == "lock":
        run(["usermod", "-L", user]); run(["pkill", "-u", user])
        toast("warn", f"Usuario '{user}' bloqueado.")
    elif cmd == "unlock":
        run(["usermod", "-U", user])
        toast("ok", f"Usuario '{user}' desbloqueado.")
    elif cmd == "delete":
        kind, message = delete_ssh_account(user)
        if wants_panel_json():
            return jsonify(kind=kind, message=panel_text(message)), (409 if kind == "err" else 200)
        toast(kind, message)
        return redirect(url_for('index'), code=303)
    elif cmd == "renew":
        # Suma 30 días al tiempo restante (no reinicia desde hoy)
        today = int(time.time() // 86400)
        shadow = shadow_info()
        _, exp_field = shadow.get(user, ("", ""))
        if exp_field.strip().lstrip("-").isdigit():
            current_exp = int(exp_field)
            base = max(current_exp, today)  # si ya expiró, parte de hoy
            new_days_epoch = base + 30
        else:
            new_days_epoch = today + 30
        new_exp = (datetime.fromtimestamp(0) + timedelta(days=new_days_epoch)).strftime("%Y-%m-%d")
        run(["chage", "-E", new_exp, user])
        # Actualizar banner si existe
        try:
            limit = read_limit(user)
            dias_left = new_days_epoch - today
            banner = write_banner(user, new_exp, str(dias_left), limit)
            edit_sshd_config(lambda txt: strip_match(txt, user).rstrip("\n") + f"\n\nMatch User {user}\nBanner {banner}\n")
        except Exception:
            pass
        toast("ok", f"Usuario '{user}' renovado: +30 días (vence {new_exp}).")

    audit(f"{cmd.upper()} {user}")
    return redirect(url_for('index'))


@app.route('/edit_ssh/<user>', methods=['POST'])
@requires_auth
@csrf_protect
def edit_ssh(user):
    if user not in managed_users():
        toast("err", "Usuario inexistente o no gestionable.")
        return redirect(url_for('index'))

    p = (request.form.get("pass") or "").strip()
    d = (request.form.get("days") or "").strip()
    l = (request.form.get("limit") or "").strip()
    changed = []

    # Contraseña (opcional)
    if p:
        if not (4 <= len(p) <= 64) or any(ord(c) < 32 or ord(c) == 127 for c in p):
            toast("err", "La contraseña debe tener entre 4 y 64 caracteres, sin saltos de línea.")
            return redirect(url_for('index'))
        code, out = run(["chpasswd"], stdin=f"{user}:{p}\n")
        if code != 0:
            toast("err", f"No se pudo cambiar la contraseña: {out}")
            return redirect(url_for('index'))
        changed.append("contraseña")


    # Días exactos restantes (desde hoy)
    if d:
        if not (d.isdigit() and 1 <= int(d) <= 3650):
            toast("err", "Los días deben ser un número entre 1 y 3650.")
            return redirect(url_for('index'))
        exp_date = (datetime.now() + timedelta(days=int(d))).strftime("%Y-%m-%d")
        code, out = run(["chage", "-E", exp_date, user])
        if code != 0:
            toast("err", f"No se pudo cambiar la expiración: {out}")
            return redirect(url_for('index'))
        changed.append(f"vencimiento ({d} días → {exp_date})")
    else:
        # conservar fecha actual para el banner
        today = int(time.time() // 86400)
        _, _, _, dias_int, exp_date = user_exp_info(user, shadow_info(), today)
        d = str(max(1, dias_int) if dias_int is not None else 30)
        if exp_date == "Ilimitado":
            exp_date = (datetime.now() + timedelta(days=int(d))).strftime("%Y-%m-%d")

    # Límite de conexiones
    if l:
        if not (l.isdigit() and 1 <= int(l) <= 1000):
            toast("err", "El límite de conexiones debe ser un número entre 1 y 1000.")
            return redirect(url_for('index'))
        try:
            with open(os.path.join(BASE_DIR, f"limite_{user}"), "w") as f:
                f.write(l + "\n")
            changed.append(f"límite={l}")
        except Exception as e:
            toast("err", f"No se pudo guardar el límite: {e}")
            return redirect(url_for('index'))
    else:
        l = str(read_limit(user) or 1)

    # Banner actualizado
    try:
        banner = write_banner(user, exp_date, d, l)
        edit_sshd_config(lambda txt: strip_match(txt, user).rstrip("\n") + f"\n\nMatch User {user}\nBanner {banner}\n")
    except Exception:
        pass

    if not changed:
        toast("info", "No se modificó ningún campo.")
    else:
        audit(f"EDIT_SSH {user} {', '.join(changed)}")
        toast("ok", f"Usuario '{user}' actualizado: {', '.join(changed)}.")
        _queue_share(user, build_client_text(user, p, f"{d} Días", l, exp_date))

    return redirect(url_for('index'))

@app.route('/api/ssh')
@live_panel_data
def api_ssh():
    html, counts = ssh_cards_snapshot()
    return jsonify(html=panel_html(html), counts=counts)


@app.route('/api/services')
@live_panel_data
def api_services():
    # Servicios activos (monitor de puertos)
    svc_items = services_status()
    svc_cards = ""
    for sv in svc_items:
        svc_cls = "c-ok" if sv["active"] else "c-danger"
        svc_txt = "ACTIVO" if sv["active"] else "INACTIVO"
        svc_sub = escape(("Puerto " if str(sv["port"])[:1].isdigit() else "") + str(sv["port"]))
        svc_cards += (f'<div class="card svc"><div><div class="svc-name">{escape(sv["name"])}</div>'
                      f'<div class="u-sub">{svc_sub}</div></div>'
                      f'<span class="dot {svc_cls}">{svc_txt}</span></div>')

    return jsonify(html=panel_html(svc_cards))


def official_bot_status():
    """Consulta a unidade de serviço sem ler token, ambiente ou arquivos de credenciais."""
    rc, out = run(["systemctl", "show", "--property=LoadState,ActiveState,ExecStart",
                   "botxray.service"], timeout=2)
    fields = dict(line.split("=", 1) for line in out.splitlines() if "=" in line)
    if fields.get("LoadState") == "not-found":
        return {"status": "Bot oficial não instalado", "active": False}
    if rc != 0 or fields.get("LoadState") != "loaded":
        return {"status": "Status indisponível", "active": False}
    if not re.search(r"(?:^|\s)/etc/vps-manager/core/xray/botvpsmanager\.py(?=\s|;|$)",
                     fields.get("ExecStart", "")):
        return {"status": "A unidade pertence a outro bot", "active": False}
    state = fields.get("ActiveState")
    labels = {"active": "Ativo", "inactive": "Parado", "failed": "Falhou",
              "activating": "Iniciando", "deactivating": "Encerrando"}
    return {"status": labels.get(state, "Status indisponível"), "active": state == "active"}


@app.route('/api/ssh-host')
@live_panel_data
def api_ssh_host():
    return jsonify(host=get_domain())


@app.route('/api/official-bot')
@live_panel_data
def api_official_bot():
    data = official_bot_status()
    data["status"] = panel_text(data["status"])
    return jsonify(data)


@app.route('/api/stats')
@live_panel_data
def api_stats():
    return Response(json.dumps(system_stats()), mimetype="application/json",
                    headers={"Cache-Control": "no-store"})


@app.route('/language', methods=['POST'])
@csrf_protect
def set_panel_language():
    lang = request.form.get("lang")
    if lang not in WEB_LANGUAGES:
        return Response("Invalid language", status=400)
    target = "index" if session.get("auth") else "login"
    resp = redirect(url_for(target), code=303)
    resp.set_cookie(WEB_LANGUAGE_COOKIE, lang, max_age=365 * 86400, httponly=True,
                    secure=bool(app.config["SESSION_COOKIE_SECURE"]), samesite="Lax", path="/")
    return resp


@app.route('/login', methods=['GET', 'POST'])
def login():
    if _active():
        return redirect(url_for('index'))
    if session.get("auth"):
        session.clear()
    ip = request.remote_addr or "?"
    msg, kind = "", "err"
    if request.method == "POST":
        if is_locked_out(ip):
            return too_many()
        token = session.get("csrf")
        if not token or not hmac.compare_digest(token.encode(), request.form.get("csrf", "").encode()):
            return redirect(url_for("login", expired=1), code=303)
        revision = _auth_revision()
        u = (request.form.get("username") or "").strip()
        p = request.form.get("password") or ""
        if revision and check_auth(u, p):
            current = _auth_revision()
            # A primeira entrada por variável de ambiente pode migrar para arquivo.
            if current != revision and not (revision == ("env",) and current
                                            and check_auth(u, p) and current == _auth_revision()):
                session.clear()
                return redirect(url_for("login", expired=1), code=303)
            FAILS.pop(ip, None)
            _start_session(current)
            audit("LOGIN_OK")
            toast("ok", "Bem-vindo ao painel.")
            return redirect(url_for('index'))
        register_fail(ip)
        audit(f"LOGIN_FALLIDO usuario={u[:32]!r}")
        time.sleep(0.6)
        msg = "Usuario o contraseña incorrectos."
    elif request.args.get("expired"):
        msg = "Tu sesión expiró. Inicia sesión de nuevo."
    elif request.args.get("bye"):
        msg, kind = "Sessão encerrada.", "ok"

    alert = f'<div class="alert alert-{kind}" role="alert">{escape(msg)}</div>' if msg else ""
    body = f"""
        <div class="login-wrap">
            <form class="card login-card" method="POST" action="/login" data-session-form="Entrando…">
                {csrf_input()}
                <div class="brand-ic login-ic">{I_SHIELD}</div>
                <h2>Iniciar sesión</h2>
                <p class="muted">Panel de administración VPS</p>
                {alert}
                <label for="lu">Usuario</label>
                <input id="lu" name="username" type="text" autocomplete="username" autocapitalize="off" required autofocus>
                <label for="lp">Contraseña</label>
                <div class="pw">
                    <input id="lp" name="password" type="password" autocomplete="current-password" required>
                    <button type="button" class="pw-toggle" data-toggle-pw>Mostrar</button>
                </div>
                <button type="submit" class="btn btn-primary btn-block" style="margin-top:20px">Entrar</button>
            </form>
        </div>
    """
    return page("Iniciar sesión", body, minimal=True)

@app.route('/logout', methods=['POST'])
@requires_auth
@csrf_protect
def logout():
    with _session_lock:
        _drop_session(session.get("sid"))
    audit("LOGOUT")
    session.clear()
    return redirect(url_for('login', bye=1), code=303)


@app.route('/change_password', methods=['POST'])
@requires_auth
@csrf_protect
def change_password():
    current = request.form.get("current") or ""
    new = request.form.get("new") or ""
    confirm = request.form.get("confirm") or ""

    stored_user, stored_secret = get_panel_secret_material()
    if not _verify_password(current, stored_secret):
        time.sleep(0.6)
        audit("CHANGE_PASS_FAIL current_invalid")
        toast("err", "La contraseña actual no es correcta.")
        return redirect(url_for("index"))

    if not 6 <= len(new) <= 256:
        toast("err", "La nueva contraseña debe tener entre 6 y 256 caracteres.")
        return redirect(url_for("index"))
    if any(c.isspace() or ord(c) < 32 or ord(c) == 127 for c in new):
        toast("err", "La nueva contraseña no puede contener espacios ni caracteres de control.")
        return redirect(url_for("index"))
    if new != confirm:
        toast("err", "La nueva contraseña y la confirmación no coinciden.")
        return redirect(url_for("index"))
    if hmac.compare_digest(new.encode("utf-8"), current.encode("utf-8")):
        toast("err", "La nueva contraseña debe ser distinta a la actual.")
        return redirect(url_for("index"))

    try:
        _save_auth_file(stored_user, new)
    except Exception as e:
        toast("err", f"No se pudo guardar la nueva contraseña: {e}")
        return redirect(url_for("index"))

    with _session_lock:
        for sid in list(_sessions):
            _drop_session(sid)
    session.clear()
    audit("CHANGE_PASS_OK")
    return redirect(url_for("login", bye=1), code=303)


if __name__ == '__main__':
    auth = _load_auth_file()
    if not auth:
        if "PANEL_PASS" not in os.environ or len(_DEFAULT_PASS) < 8:
            print("⚠️  ADVERTENCIA: no hay panel_auth.json y la contraseña por defecto/env es débil.")
            print("    Entra al panel y usa «Cambiar contraseña» o define PANEL_USER / PANEL_PASS (mín. 8).")
    else:
        print(f"✓ Auth hasheada cargada para usuario «{auth[0]}» desde {AUTH_FILE}")
    start_v2_worker()
    app.run(host=HOST, port=PORT)
